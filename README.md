# Cross-Chain Rebase Token (CCIP)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Foundry](https://img.shields.io/badge/Built%20with-Foundry-FFDB1C.svg)](https://book.getfoundry.sh/)
[![Chainlink CCIP](https://img.shields.io/badge/Chainlink-CCIP-375BD2.svg)](https://chain.link/cross-chain)

A sophisticated DeFi protocol implementing a cross-chain rebase token with linear interest accrual, powered by **Chainlink CCIP (Cross-Chain Interoperability Protocol)**. Users can deposit ETH into a vault to receive rebase tokens that automatically accrue interest over time, with full support for cross-chain bridging while preserving individual interest rates.

## 📋 Table of Contents

- [Overview](#overview)
- [Key Features](#key-features)
- [Architecture](#architecture)
- [Smart Contracts](#smart-contracts)
- [Getting Started](#getting-started)
- [Deployment](#deployment)
- [Testing](#testing)
- [Cross-Chain Bridging](#cross-chain-bridging)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Overview

The Cross-Chain Rebase Token protocol enables users to deposit ETH and receive rebase tokens that represent their underlying balance plus accrued interest. The token implements a **dynamic `balanceOf`** function that calculates real-time balances including interest, without requiring explicit claim transactions.

### How It Works

1. **Deposit**: Users deposit ETH into the Vault and receive rebase tokens at a 1:1 ratio
2. **Interest Accrual**: Tokens automatically accrue interest linearly over time based on the user's individual interest rate
3. **Redeem**: Users can redeem their rebase tokens (including accrued interest) for ETH at any time
4. **Bridge**: Tokens can be bridged cross-chain via Chainlink CCIP while preserving the user's interest rate

---

## Key Features

### 🔄 Dynamic Rebasing
- **Automatic Interest Accrual**: Token balance increases linearly over time without requiring user interaction
- **Real-time Balance**: The `balanceOf()` function returns the current balance including all accrued interest
- **Interest Materialization**: Interest is minted to users when they perform any token action (transfer, bridge, redeem)

### 📈 Individual Interest Rates
- Each user receives a personal interest rate based on the **global rate at deposit time**
- Global interest rate can **only decrease** over time (rewarding early adopters)
- Interest rates are preserved when transferring tokens or bridging cross-chain

### 🌉 Cross-Chain Interoperability
- Built on **Chainlink CCIP** for secure cross-chain token transfers
- User interest rates are encoded in `destPoolData` and preserved across chains
- Supports any CCIP-enabled blockchain (Ethereum, Arbitrum, Optimism, Polygon, etc.)

### 🏦 Vault System
- ETH deposits are managed through a dedicated Vault contract
- Clean separation between token logic and deposit/withdrawal mechanics
- Vault receives `MINT_AND_BURN_ROLE` for secure token operations

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              Cross-Chain Architecture                            │
├─────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│   ┌─────────────────────────────┐       ┌─────────────────────────────┐         │
│   │        SOURCE CHAIN         │       │      DESTINATION CHAIN      │         │
│   │         (Sepolia)           │       │      (Arbitrum Sepolia)     │         │
│   │                             │       │                             │         │
│   │  ┌────────────────────┐     │       │     ┌────────────────────┐  │         │
│   │  │      Vault         │     │       │     │    RebaseToken     │  │         │
│   │  │  ┌──────────────┐  │     │       │     │                    │  │         │
│   │  │  │ deposit()    │  │     │       │     └─────────▲──────────┘  │         │
│   │  │  │ redeem()     │  │     │       │               │             │         │
│   │  │  └──────────────┘  │     │       │     ┌─────────┴──────────┐  │         │
│   │  └─────────┬──────────┘     │       │     │  RebaseTokenPool   │  │         │
│   │            │                │       │     │  ┌──────────────┐  │  │         │
│   │  ┌─────────▼──────────┐     │       │     │  │releaseOrMint │  │  │         │
│   │  │    RebaseToken     │     │       │     │  └──────────────┘  │  │         │
│   │  │                    │     │       │     └─────────▲──────────┘  │         │
│   │  └─────────┬──────────┘     │       │               │             │         │
│   │            │                │       │               │             │         │
│   │  ┌─────────▼──────────┐     │       │               │             │         │
│   │  │  RebaseTokenPool   │     │       │               │             │         │
│   │  │  ┌──────────────┐  │     │       │               │             │         │
│   │  │  │lockOrBurn    │──┼─────┼───────┼───────────────┘             │         │
│   │  │  └──────────────┘  │     │  CCIP │                             │         │
│   │  └────────────────────┘     │       │                             │         │
│   │                             │       │                             │         │
│   └─────────────────────────────┘       └─────────────────────────────┘         │
│                                                                                  │
└─────────────────────────────────────────────────────────────────────────────────┘
```

---

## Smart Contracts

### Core Contracts

| Contract | Description |
|----------|-------------|
| [`RebaseToken.sol`](./src/RebaseToken.sol) | ERC20 token with dynamic rebasing and individual interest rates |
| [`Vault.sol`](./src/Vault.sol) | Manages ETH deposits and withdrawals for the rebase token |
| [`RebaseTokenPool.sol`](./src/RebaseTokenPool.sol) | CCIP token pool for cross-chain transfers with interest rate preservation |
| [`IRebaseToken.sol`](./src/interfaces/IRebaseToken.sol) | Interface for the RebaseToken contract |

### RebaseToken

The core ERC20 token implementing:

- **`balanceOf(address)`**: Returns principal + accrued interest
- **`principleBalanceOf(address)`**: Returns only the minted principal balance
- **`mint(address, uint256, uint256)`**: Mints tokens with a specific interest rate (role-protected)
- **`burn(address, uint256)`**: Burns tokens (role-protected)
- **`transfer/transferFrom`**: Standard transfers with interest inheritance

```solidity
// Interest calculation
linearInterest = PRECISION_FACTOR + (userInterestRate * timeElapsed);
balance = principalBalance * linearInterest / PRECISION_FACTOR;
```

### Vault

Simple vault contract for ETH management:

- **`deposit()`**: Deposit ETH, receive rebase tokens
- **`redeem(uint256)`**: Burn rebase tokens, receive ETH

### RebaseTokenPool

CCIP-compliant token pool:

- **`lockOrBurn()`**: Burns tokens on source chain, encodes user interest rate
- **`releaseOrMint()`**: Mints tokens on destination chain with preserved interest rate

---

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation) (Forge, Cast, Anvil)
- [Git](https://git-scm.com/downloads)
- Node.js & npm (optional, for additional tooling)

### Installation

1. **Clone the repository**

```bash
git clone https://github.com/Hash-hokage/Crosschain-Rebase-Token.git
cd Crosschain-Rebase-Token
```

2. **Install dependencies**

```bash
forge install
```

3. **Set up environment variables**

```bash
cp .env.example .env
# Edit .env with your configuration
```

Required environment variables:
```env
PRIVATE_KEY=your_private_key
SEPOLIA_RPC_URL=https://sepolia.infura.io/v3/YOUR_KEY
ARB_SEPOLIA_RPC_URL=https://arbitrum-sepolia.infura.io/v3/YOUR_KEY
```

4. **Build the contracts**

```bash
forge build
```

---

## Deployment

### Deploy to Sepolia (Source Chain)

```bash
# Deploy Token and Pool
forge script script/Deployer.s.sol:TokenAndPoolDeployer --rpc-url sepolia-eth --broadcast

# Deploy Vault (replace TOKEN_ADDRESS)
forge script script/Deployer.s.sol:VaultDeployer --sig "run(address)" TOKEN_ADDRESS --rpc-url sepolia-eth --broadcast

# Set Permissions
forge script script/Deployer.s.sol:SetPermissions --sig "grantRole(address,address)" TOKEN_ADDRESS POOL_ADDRESS --rpc-url sepolia-eth --broadcast
forge script script/Deployer.s.sol:SetPermissions --sig "setAdmin(address,address)" TOKEN_ADDRESS POOL_ADDRESS --rpc-url sepolia-eth --broadcast
```

### Deploy to Arbitrum Sepolia (Destination Chain)

```bash
# Deploy Token and Pool
forge script script/Deployer.s.sol:TokenAndPoolDeployer --rpc-url arb-sepolia --broadcast

# Set Permissions
forge script script/Deployer.s.sol:SetPermissions --sig "grantRole(address,address)" TOKEN_ADDRESS POOL_ADDRESS --rpc-url arb-sepolia --broadcast
forge script script/Deployer.s.sol:SetPermissions --sig "setAdmin(address,address)" TOKEN_ADDRESS POOL_ADDRESS --rpc-url arb-sepolia --broadcast
```

### Configure Cross-Chain Pools

After deploying to both chains, configure the token pools to recognize each other:

```bash
# Configure Sepolia pool with Arbitrum details
forge script script/ConfigurePool.s.sol:ConfigurePool \
    --sig "run(address,uint64,address,address)" \
    SEPOLIA_POOL ARB_CHAIN_SELECTOR ARB_POOL ARB_TOKEN \
    --rpc-url sepolia-eth --broadcast

# Configure Arbitrum pool with Sepolia details
forge script script/ConfigurePool.s.sol:ConfigurePool \
    --sig "run(address,uint64,address,address)" \
    ARB_POOL SEPOLIA_CHAIN_SELECTOR SEPOLIA_POOL SEPOLIA_TOKEN \
    --rpc-url arb-sepolia --broadcast
```

---

## Testing

### Run All Tests

```bash
forge test
```

### Run with Verbosity

```bash
forge test -vvvv
```

### Run Specific Test

```bash
forge test --match-test testBridgeAllTokensAndBack -vvvv
```

### Run with Gas Report

```bash
forge test --gas-report
```

### Test Coverage

```bash
forge coverage
```

### Test Files

| File | Description |
|------|-------------|
| [`RebaseToken.t.sol`](./test/RebaseToken.t.sol) | Unit tests for core token functionality |
| [`CrossChain.t.sol`](./test/CrossChain.t.sol) | Integration tests for cross-chain bridging |

### Key Test Cases

- **Linear Interest Accrual**: Verifies balance increases linearly over time
- **Redeem Functionality**: Tests immediate and delayed redemptions
- **Transfer with Interest Inheritance**: Validates interest rate propagation
- **Cross-Chain Bridging**: Tests full round-trip token transfers
- **Interest Rate Preservation**: Ensures rates persist across chains
- **Access Control**: Verifies only authorized parties can mint/burn

---

## Cross-Chain Bridging

### Bridge Tokens Using Script

```bash
forge script script/BridgeTokens.s.sol:BridgeToken \
    --sig "run(address,uint64,address,address,uint256,address)" \
    RECEIVER_ADDRESS \
    DESTINATION_CHAIN_SELECTOR \
    TOKEN_ADDRESS \
    LINK_TOKEN_ADDRESS \
    AMOUNT_IN_WEI \
    CCIP_ROUTER_ADDRESS \
    --rpc-url SOURCE_RPC_URL \
    --broadcast
```

### CCIP Chain Selectors

| Chain | Selector |
|-------|----------|
| Ethereum Sepolia | `16015286601757825753` |
| Arbitrum Sepolia | `3478487238524512106` |
| Optimism Sepolia | `5224473277236331295` |
| Base Sepolia | `10344971235874465080` |

### How Interest Rates Are Preserved

1. **Source Chain**: `lockOrBurn()` encodes the user's interest rate into `destPoolData`
2. **CCIP Message**: Interest rate is included in the cross-chain message
3. **Destination Chain**: `releaseOrMint()` decodes and applies the original interest rate

```solidity
// In lockOrBurn()
uint256 userInterestRate = IRebaseToken(address(i_token)).getUserInterestRate(lockOrBurnIn.originalSender);
lockOrBurnOut = Pool.LockOrBurnOutV1({
    destTokenAddress: getRemoteToken(lockOrBurnIn.remoteChainSelector),
    destPoolData: abi.encode(userInterestRate)
});

// In releaseOrMint()
uint256 userInterestRate = abi.decode(releaseOrMintIn.sourcePoolData, (uint256));
IRebaseToken(address(i_token)).mint(receiver, releaseOrMintIn.amount, userInterestRate);
```

---

## Security Considerations

### Access Control

- **MINT_AND_BURN_ROLE**: Required for minting and burning tokens
  - Granted to: Vault (for deposits/withdrawals), TokenPool (for bridging)
- **Owner Role**: Can modify interest rate and grant roles
- Uses OpenZeppelin's `AccessControl` for role management

### Interest Rate Mechanism

- Interest rate can **only decrease** over time (prevents manipulation)
- Individual rates are locked at deposit time
- Rates are preserved during transfers and cross-chain operations

### Cross-Chain Security

- Relies on Chainlink CCIP's security guarantees
- Token pools validate all incoming/outgoing messages via CCIP
- Rate limiting can be configured on token pools

### Known Considerations

1. **Vault Balance**: The Vault must maintain sufficient ETH to cover all redemptions including accrued interest
2. **Interest Rate Precision**: Uses `1e18` precision factor for interest calculations
3. **Time-based Calculation**: Interest accrual depends on `block.timestamp`

### Audits

> ⚠️ **This codebase has not been audited. Use at your own risk.**

---

## Project Structure

```
ccip-rebase-token/
├── src/
│   ├── RebaseToken.sol          # Core rebase token implementation
│   ├── RebaseTokenPool.sol      # CCIP token pool
│   ├── Vault.sol                # ETH vault for deposits/withdrawals
│   └── interfaces/
│       └── IRebaseToken.sol     # Token interface
├── script/
│   ├── Deployer.s.sol           # Deployment scripts
│   ├── ConfigurePool.s.sol      # Pool configuration script
│   └── BridgeTokens.s.sol       # Bridge execution script
├── test/
│   ├── RebaseToken.t.sol        # Unit tests
│   └── CrossChain.t.sol         # Cross-chain integration tests
├── lib/                         # Dependencies (via forge install)
├── foundry.toml                 # Foundry configuration
└── README.md                    # This file
```

---

## Dependencies

- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts) - ERC20, AccessControl, Ownable
- [Chainlink CCIP](https://github.com/smartcontractkit/ccip) - Cross-chain messaging
- [Chainlink Local](https://github.com/smartcontractkit/chainlink-local) - Local CCIP simulation for testing

---

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add some amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## Author

**Omisade Olamiposi (Hash-hokage)**

- GitHub: [@Hash-hokage](https://github.com/Hash-hokage)

---

## Acknowledgments

- [Chainlink](https://chain.link/) for CCIP infrastructure
- [OpenZeppelin](https://openzeppelin.com/) for secure contract libraries
- [Foundry](https://book.getfoundry.sh/) for the development framework