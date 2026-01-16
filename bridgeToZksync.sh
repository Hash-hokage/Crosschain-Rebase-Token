#!/bin/bash
#
# bridgeToZksync.sh - Deploy and bridge CCIP Rebase Token between Sepolia and ZKsync Sepolia
#
# This script:
# 1. Deploys RebaseToken and RebaseTokenPool on ZKsync Sepolia
# 2. Configures CCIP permissions on ZKsync
# 3. Deploys RebaseToken, RebaseTokenPool, and Vault on Sepolia
# 4. Configures cross-chain pool connections
# 5. Deposits to vault and bridges tokens to ZKsync
#

set -e  # Exit immediately on error

# ==============================================================================
# CONSTANTS
# ==============================================================================

AMOUNT=100000

# ZKsync Sepolia CCIP addresses
ZKSYNC_REGISTRY_MODULE_OWNER_CUSTOM="0x3139687Ee9938422F57933C3CDB3E21EE43c4d0F"
ZKSYNC_TOKEN_ADMIN_REGISTRY="0xc7777f12258014866c677Bdb679D0b007405b7DF"
ZKSYNC_ROUTER="0xA1fdA8aa9A8C4b945C45aD30647b01f07D7A0B16"
ZKSYNC_RNM_PROXY_ADDRESS="0x3DA20FD3D8a8f8c1f1A5fD03648147143608C467"
ZKSYNC_SEPOLIA_CHAIN_SELECTOR="6898391096552792247"
ZKSYNC_LINK_ADDRESS="0x23A1aFD896c8c8876AF46aDc38521f4432658d1e"

# Sepolia CCIP addresses
SEPOLIA_REGISTRY_MODULE_OWNER_CUSTOM="0x62e731218d0D47305aba2BE3751E7EE9E5520790"
SEPOLIA_TOKEN_ADMIN_REGISTRY="0x95F29FEE11c5C55d26cCcf1DB6772DE953B37B82"
SEPOLIA_ROUTER="0x0BF3dE8c5D3e8A2B34D2BEeB17ABfCeBaf363A59"
SEPOLIA_RNM_PROXY_ADDRESS="0xba3f6251de62dED61Ff98590cB2fDf6871FbB991"
SEPOLIA_CHAIN_SELECTOR="16015286601757825753"
SEPOLIA_LINK_ADDRESS="0x779877A7B0D9E8603169DdbD7836e478b4624789"

# ==============================================================================
# LOAD ENVIRONMENT
# ==============================================================================

echo "Loading environment variables..."
source .env

# Validate required environment variables
if [ -z "$ZKSYNC_SEPOLIA_RPC_URL" ]; then
    echo "ERROR: ZKSYNC_SEPOLIA_RPC_URL is not set in .env"
    exit 1
fi

if [ -z "$SEPOLIA_RPC_URL" ]; then
    echo "ERROR: SEPOLIA_RPC_URL is not set in .env"
    exit 1
fi

# ==============================================================================
# HELPER FUNCTIONS
# ==============================================================================

# Extract deployed address from forge create output
extract_deployed_address() {
    local output="$1"
    echo "$output" | grep "Deployed to:" | awk '{print $3}'
}

# Validate that an address is not empty
validate_address() {
    local address="$1"
    local name="$2"
    if [ -z "$address" ] || [ "$address" == "0x" ]; then
        echo "ERROR: Failed to get $name address"
        exit 1
    fi
    echo "✓ $name: $address"
}

# ==============================================================================
# STEP 1: BUILD FOR ZKSYNC
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 1: Building contracts for ZKsync..."
echo "=============================================="
forge build --zksync

# ==============================================================================
# STEP 2: DEPLOY REBASE TOKEN ON ZKSYNC
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 2: Deploying RebaseToken on ZKsync Sepolia..."
echo "=============================================="

ZKSYNC_TOKEN_OUTPUT=$(forge create src/RebaseToken.sol:RebaseToken \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --legacy \
    --zksync)

ZKSYNC_REBASE_TOKEN_ADDRESS=$(extract_deployed_address "$ZKSYNC_TOKEN_OUTPUT")
validate_address "$ZKSYNC_REBASE_TOKEN_ADDRESS" "ZKsync RebaseToken"

# ==============================================================================
# STEP 3: DEPLOY REBASE TOKEN POOL ON ZKSYNC
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 3: Deploying RebaseTokenPool on ZKsync Sepolia..."
echo "=============================================="

# Constructor args: IERC20 _token, address[] memory _allowList, address _rnmProxy, address router
# For forge create, pass empty array as '[]' directly (not ABI-encoded)

ZKSYNC_POOL_OUTPUT=$(forge create src/RebaseTokenPool.sol:RebaseTokenPool \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --legacy \
    --zksync \
    --constructor-args "${ZKSYNC_REBASE_TOKEN_ADDRESS}" "[]" "${ZKSYNC_RNM_PROXY_ADDRESS}" "${ZKSYNC_ROUTER}")

ZKSYNC_POOL_ADDRESS=$(extract_deployed_address "$ZKSYNC_POOL_OUTPUT")
validate_address "$ZKSYNC_POOL_ADDRESS" "ZKsync Pool"

# ==============================================================================
# STEP 4: GRANT MINT/BURN ROLE TO POOL ON ZKSYNC
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 4: Granting mint/burn role to pool on ZKsync..."
echo "=============================================="

cast send "${ZKSYNC_REBASE_TOKEN_ADDRESS}" \
    "grantMintAndBurnRole(address)" \
    "${ZKSYNC_POOL_ADDRESS}" \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account

echo "✓ Mint/burn role granted"

# ==============================================================================
# STEP 5: REGISTER TOKEN WITH CCIP ON ZKSYNC
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 5: Registering token with CCIP on ZKsync..."
echo "=============================================="

# Register admin via owner
echo "  Registering admin via owner..."
cast send "${ZKSYNC_REGISTRY_MODULE_OWNER_CUSTOM}" \
    "registerAdminViaOwner(address)" \
    "${ZKSYNC_REBASE_TOKEN_ADDRESS}" \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account

# Accept admin role
echo "  Accepting admin role..."
cast send "${ZKSYNC_TOKEN_ADMIN_REGISTRY}" \
    "acceptAdminRole(address)" \
    "${ZKSYNC_REBASE_TOKEN_ADDRESS}" \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account

# Set pool
echo "  Setting pool..."
cast send "${ZKSYNC_TOKEN_ADMIN_REGISTRY}" \
    "setPool(address,address)" \
    "${ZKSYNC_REBASE_TOKEN_ADDRESS}" \
    "${ZKSYNC_POOL_ADDRESS}" \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account

echo "✓ CCIP registration complete on ZKsync"

# ==============================================================================
# STEP 6: DEPLOY TOKEN AND POOL ON SEPOLIA
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 6: Deploying RebaseToken and Pool on Sepolia..."
echo "=============================================="

# Use the existing Forge script which handles deployment and permissions
SEPOLIA_DEPLOY_OUTPUT=$(forge script ./script/Deployer.s.sol:TokenAndPoolDeployer \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast)

# Extract addresses from output
SEPOLIA_REBASE_TOKEN_ADDRESS=$(echo "$SEPOLIA_DEPLOY_OUTPUT" | grep 'token: contract RebaseToken' | awk '{print $4}')
SEPOLIA_POOL_ADDRESS=$(echo "$SEPOLIA_DEPLOY_OUTPUT" | grep 'pool: contract RebaseTokenPool' | awk '{print $4}')

validate_address "$SEPOLIA_REBASE_TOKEN_ADDRESS" "Sepolia RebaseToken"
validate_address "$SEPOLIA_POOL_ADDRESS" "Sepolia Pool"

# ==============================================================================
# STEP 7: SET PERMISSIONS ON SEPOLIA
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 7: Setting permissions on Sepolia..."
echo "=============================================="

# Grant mint/burn role
forge script ./script/Deployer.s.sol:SetPermissions \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --sig "grantRole(address,address)" \
    "${SEPOLIA_REBASE_TOKEN_ADDRESS}" \
    "${SEPOLIA_POOL_ADDRESS}"

# Register with CCIP
forge script ./script/Deployer.s.sol:SetPermissions \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --sig "setAdmin(address,address)" \
    "${SEPOLIA_REBASE_TOKEN_ADDRESS}" \
    "${SEPOLIA_POOL_ADDRESS}"

echo "✓ Permissions set on Sepolia"

# ==============================================================================
# STEP 8: DEPLOY VAULT ON SEPOLIA
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 8: Deploying Vault on Sepolia..."
echo "=============================================="

VAULT_OUTPUT=$(forge script ./script/Deployer.s.sol:VaultDeployer \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --sig "run(address)" \
    "${SEPOLIA_REBASE_TOKEN_ADDRESS}")

VAULT_ADDRESS=$(echo "$VAULT_OUTPUT" | grep 'vault: contract Vault' | awk '{print $NF}')
validate_address "$VAULT_ADDRESS" "Vault"

# ==============================================================================
# STEP 9: CONFIGURE SEPOLIA POOL FOR CROSS-CHAIN
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 9: Configuring Sepolia pool for cross-chain..."
echo "=============================================="

# Uses ConfigurePool script with proper ChainUpdate struct construction
forge script ./script/ConfigurePool.s.sol:ConfigurePool \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --sig "run(address,uint64,address,address,bool,uint128,uint128,bool,uint128,uint128)" \
    "${SEPOLIA_POOL_ADDRESS}" \
    "${ZKSYNC_SEPOLIA_CHAIN_SELECTOR}" \
    "${ZKSYNC_POOL_ADDRESS}" \
    "${ZKSYNC_REBASE_TOKEN_ADDRESS}" \
    false 0 0 false 0 0

echo "✓ Sepolia pool configured"

# ==============================================================================
# STEP 10: CONFIGURE ZKSYNC POOL FOR CROSS-CHAIN
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 10: Configuring ZKsync pool for cross-chain..."
echo "=============================================="

# Encode the remote pool address and remote token address
ENCODED_SEPOLIA_POOL=$(cast abi-encode "f(address)" "${SEPOLIA_POOL_ADDRESS}")
ENCODED_SEPOLIA_TOKEN=$(cast abi-encode "f(address)" "${SEPOLIA_REBASE_TOKEN_ADDRESS}")

# Build the ChainUpdate calldata
# The function signature is: applyChainUpdates(uint64[],(uint64,bytes[],bytes,(bool,uint128,uint128),(bool,uint128,uint128))[])
# This is complex, so we'll use cast calldata to build it

CHAIN_UPDATE_CALLDATA=$(cast calldata \
    "applyChainUpdates(uint64[],(uint64,bytes[],bytes,(bool,uint128,uint128),(bool,uint128,uint128))[])" \
    "[${SEPOLIA_CHAIN_SELECTOR}]" \
    "[(${SEPOLIA_CHAIN_SELECTOR},[${ENCODED_SEPOLIA_POOL}],${ENCODED_SEPOLIA_TOKEN},(false,0,0),(false,0,0))]")

cast send "${ZKSYNC_POOL_ADDRESS}" \
    "${CHAIN_UPDATE_CALLDATA}" \
    --rpc-url "${ZKSYNC_SEPOLIA_RPC_URL}" \
    --account Deployment_Account

echo "✓ ZKsync pool configured"

# ==============================================================================
# STEP 11: DEPOSIT TO VAULT
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 11: Depositing to vault on Sepolia..."
echo "=============================================="

cast send "${VAULT_ADDRESS}" \
    "deposit()" \
    --value "${AMOUNT}" \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account

echo "✓ Deposited ${AMOUNT} wei to vault"

# ==============================================================================
# STEP 12: BRIDGE TOKENS TO ZKSYNC
# ==============================================================================

echo ""
echo "=============================================="
echo "STEP 12: Bridging tokens to ZKsync..."
echo "=============================================="

# Get wallet address
WALLET_ADDRESS=$(cast wallet address --account Deployment_Account)

# Check balance before
BALANCE_BEFORE=$(cast call "${SEPOLIA_REBASE_TOKEN_ADDRESS}" \
    "balanceOf(address)(uint256)" \
    "${WALLET_ADDRESS}" \
    --rpc-url "${SEPOLIA_RPC_URL}")
echo "Balance before bridging: ${BALANCE_BEFORE}"

# Bridge tokens using the BridgeToken script
# Function signature: run(address recieverAddress, uint64 destinationChainSelector, address tokenToSendAddress, address linkTokenAddress, uint256 amountToSend, address routerAddress)
forge script ./script/BridgeTokens.s.sol:BridgeToken \
    --rpc-url "${SEPOLIA_RPC_URL}" \
    --account Deployment_Account \
    --broadcast \
    --sig "run(address,uint64,address,address,uint256,address)" \
    "${WALLET_ADDRESS}" \
    "${ZKSYNC_SEPOLIA_CHAIN_SELECTOR}" \
    "${SEPOLIA_REBASE_TOKEN_ADDRESS}" \
    "${SEPOLIA_LINK_ADDRESS}" \
    "${AMOUNT}" \
    "${SEPOLIA_ROUTER}"

# Check balance after
BALANCE_AFTER=$(cast call "${SEPOLIA_REBASE_TOKEN_ADDRESS}" \
    "balanceOf(address)(uint256)" \
    "${WALLET_ADDRESS}" \
    --rpc-url "${SEPOLIA_RPC_URL}")
echo "Balance after bridging: ${BALANCE_AFTER}"

# ==============================================================================
# SUMMARY
# ==============================================================================

echo ""
echo "=============================================="
echo "DEPLOYMENT COMPLETE!"
echo "=============================================="
echo ""
echo "ZKsync Sepolia:"
echo "  RebaseToken: ${ZKSYNC_REBASE_TOKEN_ADDRESS}"
echo "  Pool:        ${ZKSYNC_POOL_ADDRESS}"
echo ""
echo "Sepolia:"
echo "  RebaseToken: ${SEPOLIA_REBASE_TOKEN_ADDRESS}"
echo "  Pool:        ${SEPOLIA_POOL_ADDRESS}"
echo "  Vault:       ${VAULT_ADDRESS}"
echo ""
echo "Bridge transaction submitted. Monitor CCIP explorer for completion."