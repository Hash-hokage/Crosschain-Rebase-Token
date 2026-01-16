// SPDX-License-Identifier: MIT

pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {Vault} from "../src/Vault.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {IRebaseToken} from "../src/interfaces/IRebaseToken.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {
    RegistryModuleOwnerCustom
} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {TokenAdminRegistry} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {RateLimiter} from "@ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol";
import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol";
import {IRouterClient} from "@ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";

contract CrossChainTest is Test {
    address owner = makeAddr("owner");
    address user = makeAddr("user");
    uint256 SEND_VALUE = 1e5;

    uint256 sepoliaFork;
    uint256 arbSepoliaFork;

    CCIPLocalSimulatorFork private ccipLocalSimulatorFork;

    RebaseToken sepoliaToken;
    RebaseToken arbSepoliaToken;

    Vault vault;

    RebaseTokenPool sepoliaPool;
    RebaseTokenPool arbSepoliaPool;

    Register.NetworkDetails sepoliaNetworkDetails;
    Register.NetworkDetails arbSepoliaNetworkDetails;

    function setUp() public {
        sepoliaFork = vm.createSelectFork("sepolia-eth");
        arbSepoliaFork = vm.createFork("arb-sepolia");

        ccipLocalSimulatorFork = new CCIPLocalSimulatorFork();
        vm.makePersistent(address(ccipLocalSimulatorFork));

        // Deploy RebaseToken on Sepolia
        sepoliaNetworkDetails = ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startPrank(owner);
        sepoliaToken = new RebaseToken();
        vault = new Vault(IRebaseToken(address(sepoliaToken)));
        sepoliaPool = new RebaseTokenPool(
            IERC20(address(sepoliaToken)),
            new address[](0),
            sepoliaNetworkDetails.rmnProxyAddress,
            sepoliaNetworkDetails.routerAddress
        );
        sepoliaToken.grantMintAndBurnRole(address(vault));
        sepoliaToken.grantMintAndBurnRole(address(sepoliaPool));
        RegistryModuleOwnerCustom(sepoliaNetworkDetails.registryModuleOwnerCustomAddress)
            .registerAdminViaOwner(address(sepoliaToken));
        TokenAdminRegistry(sepoliaNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(sepoliaToken));
        TokenAdminRegistry(sepoliaNetworkDetails.tokenAdminRegistryAddress)
            .setPool(address(sepoliaToken), address(sepoliaPool));
        vm.stopPrank();

        // Deploy RebaseToken on Arbitrum Sepolia
        vm.selectFork(arbSepoliaFork);
        arbSepoliaNetworkDetails = ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startPrank(owner);
        arbSepoliaToken = new RebaseToken();
        arbSepoliaPool = new RebaseTokenPool(
            IERC20(address(arbSepoliaToken)),
            new address[](0),
            arbSepoliaNetworkDetails.rmnProxyAddress,
            arbSepoliaNetworkDetails.routerAddress
        );
        arbSepoliaToken.grantMintAndBurnRole(address(arbSepoliaPool));
        RegistryModuleOwnerCustom(arbSepoliaNetworkDetails.registryModuleOwnerCustomAddress)
            .registerAdminViaOwner(address(arbSepoliaToken));
        TokenAdminRegistry(arbSepoliaNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(arbSepoliaToken));
        TokenAdminRegistry(arbSepoliaNetworkDetails.tokenAdminRegistryAddress)
            .setPool(address(arbSepoliaToken), address(arbSepoliaPool));

        vm.stopPrank();
        configureTokenPool(
            sepoliaFork,
            address(sepoliaPool),
            arbSepoliaNetworkDetails.chainSelector,
            address(arbSepoliaPool),
            address(arbSepoliaToken)
        );
        configureTokenPool(
            arbSepoliaFork,
            address(arbSepoliaPool),
            sepoliaNetworkDetails.chainSelector,
            address(sepoliaPool),
            address(sepoliaToken)
        );
    }

    /**
     * @notice Configures the token pool for cross-chain transfer
     * @param fork The fork ID to execute the configuration on
     * @param localPool The address of the local token pool
     * @param remoteChainSelector The chain selector of the remote chain
     * @param remotePool The address of the remote token pool
     * @param remoteTokenAddress The address of the remote token
     */
    function configureTokenPool(
        uint256 fork,
        address localPool,
        uint64 remoteChainSelector,
        address remotePool,
        address remoteTokenAddress
    ) public {
        vm.selectFork(fork);
        vm.prank(owner);
        TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1);
        bytes memory remotePoolAddress = abi.encode(address(remotePool));
        chainsToAdd[0] = TokenPool.ChainUpdate({
            remoteChainSelector: remoteChainSelector,
            allowed: true,
            remotePoolAddress: remotePoolAddress,
            remoteTokenAddress: abi.encode(remoteTokenAddress),
            outboundRateLimiterConfig: RateLimiter.Config({isEnabled: false, capacity: 0, rate: 0}),
            inboundRateLimiterConfig: RateLimiter.Config({isEnabled: false, capacity: 0, rate: 0})
        });
        TokenPool(localPool).applyChainUpdates(chainsToAdd);
        vm.stopPrank();
    }

    /**
     * @notice Helper function to bridge tokens between chains
     * @param amountToBridge The amount of tokens to bridge
     * @param localFork The fork ID of the source chain
     * @param remoteFork The fork ID of the destination chain
     * @param localNetworkDetails Network details of the source chain
     * @param remoteNetworkDetails Network details of the destination chain
     * @param localToken The token contract on the source chain
     * @param remoteToken The token contract on the destination chain
     */
    function bridgeTokens(
        uint256 amountToBridge,
        uint256 localFork,
        uint256 remoteFork,
        Register.NetworkDetails memory localNetworkDetails,
        Register.NetworkDetails memory remoteNetworkDetails,
        RebaseToken localToken,
        RebaseToken remoteToken
    ) public {
        vm.selectFork(localFork);
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({token: address(localToken), amount: amountToBridge});
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(user),
            data: "",
            tokenAmounts: tokenAmounts,
            feeToken: localNetworkDetails.linkAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV2({gasLimit: 500_000, allowOutOfOrderExecution: false}))
        });
        uint256 fee =
            IRouterClient(localNetworkDetails.routerAddress).getFee(remoteNetworkDetails.chainSelector, message);
        ccipLocalSimulatorFork.requestLinkFromFaucet(user, fee);
        vm.prank(user);
        IERC20(localNetworkDetails.linkAddress).approve(localNetworkDetails.routerAddress, fee);
        vm.prank(user);
        IERC20(address(localToken)).approve(localNetworkDetails.routerAddress, amountToBridge);
        uint256 localBalanceBefore = localToken.balanceOf(user);
        vm.prank(user);
        IRouterClient(localNetworkDetails.routerAddress).ccipSend(remoteNetworkDetails.chainSelector, message);
        uint256 localBalanceAfter = localToken.balanceOf(user);
        assertEq(localBalanceAfter, localBalanceBefore - amountToBridge);
        uint256 localUserInterestRate = localToken.getUserInterestRate(user);

        // Route the message while still on local fork (source chain)
        // switchChainAndRouteMessage uses the active fork as the source
        ccipLocalSimulatorFork.switchChainAndRouteMessage(remoteFork);

        // Now we're on the remote fork, verify the message was received
        vm.warp(block.timestamp + 20 minutes);
        uint256 remoteBalanceAfter = remoteToken.balanceOf(user);
        // Use assertGe because the rebase token accrues interest over time
        assertGe(remoteBalanceAfter, amountToBridge);
        uint256 remoteUserInterestRate = remoteToken.getUserInterestRate(user);
        assertEq(remoteUserInterestRate, localUserInterestRate);
    }

    /**
     * @notice Tests the full lifecycle of bridging tokens from Sepolia to Arbitrum and back
     * @dev Verifies that tokens can be minted, bridged to destination, and bridged back to source
     */
    function testBridgeAllTokensAndBack() public {
        vm.selectFork(sepoliaFork);
        vm.deal(user, SEND_VALUE);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: SEND_VALUE}();
        assertEq(sepoliaToken.balanceOf(user), SEND_VALUE);

        // Bridge to Arbitrum
        bridgeTokens(
            SEND_VALUE,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        // Bridge back to Sepolia
        vm.selectFork(arbSepoliaFork);
        vm.warp(block.timestamp + 20 minutes);
        bridgeTokens(
            arbSepoliaToken.balanceOf(user),
            arbSepoliaFork,
            sepoliaFork,
            arbSepoliaNetworkDetails,
            sepoliaNetworkDetails,
            arbSepoliaToken,
            sepoliaToken
        );
    }

    /**
     * @notice Verifies that the user's interest rate is preserved when bridging tokens
     * @dev The interest rate on the destination chain should match the source chain
     */
    function testInterestRatePreservedAcrossChains() public {
        vm.selectFork(sepoliaFork);
        vm.deal(user, SEND_VALUE);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: SEND_VALUE}();

        uint256 expectedInterestRate = sepoliaToken.getUserInterestRate(user);
        assertGt(expectedInterestRate, 0, "Interest rate should be > 0");

        bridgeTokens(
            SEND_VALUE,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        // Verify interest rate is preserved on destination chain
        uint256 remoteInterestRate = arbSepoliaToken.getUserInterestRate(user);
        assertEq(remoteInterestRate, expectedInterestRate, "Interest rate not preserved");
    }

    /**
     * @notice Tests bridging a portion of the user's balance
     * @dev Ensures that the remaining balance on the source chain is correct
     */
    function testPartialBridge() public {
        vm.selectFork(sepoliaFork);
        uint256 depositAmount = SEND_VALUE * 2;
        vm.deal(user, depositAmount);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: depositAmount}();

        uint256 bridgeAmount = SEND_VALUE;
        uint256 balanceBefore = sepoliaToken.balanceOf(user);

        bridgeTokens(
            bridgeAmount,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        // Verify partial balance remains on source chain
        vm.selectFork(sepoliaFork);
        uint256 balanceAfter = sepoliaToken.balanceOf(user);
        assertGe(balanceAfter, balanceBefore - bridgeAmount, "Remaining balance incorrect");
    }

    /**
     * @notice Verifies that interest continues to accrue on the bridged tokens
     * @dev Warps time forward and checks if the balance increases on the destination chain
     */
    function testInterestAccruesAfterBridge() public {
        vm.selectFork(sepoliaFork);
        vm.deal(user, SEND_VALUE);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: SEND_VALUE}();

        bridgeTokens(
            SEND_VALUE,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        // Get balance immediately after bridge
        uint256 balanceAfterBridge = arbSepoliaToken.balanceOf(user);

        // Warp time and check balance increased
        vm.warp(block.timestamp + 1 hours);
        uint256 balanceAfterTime = arbSepoliaToken.balanceOf(user);

        assertGt(balanceAfterTime, balanceAfterBridge, "Interest should accrue over time");
    }

    /**
     * @notice Tests multiple users bridging tokens independently
     * @dev Ensures that one user's actions do not affect another user's interest rate or balance
     */
    function testMultipleUsersBridge() public {
        address alice = makeAddr("alice");
        address bob = makeAddr("bob");
        uint256 aliceDeposit = 1e5;
        uint256 bobDeposit = 2e5;

        vm.selectFork(sepoliaFork);

        // Alice deposits
        vm.deal(alice, aliceDeposit);
        vm.prank(alice);
        Vault(payable(address(vault))).deposit{value: aliceDeposit}();

        // Bob deposits (same block to avoid interest timing issues)
        vm.deal(bob, bobDeposit);
        vm.prank(bob);
        Vault(payable(address(vault))).deposit{value: bobDeposit}();

        uint256 aliceInterestRate = sepoliaToken.getUserInterestRate(alice);
        uint256 bobInterestRate = sepoliaToken.getUserInterestRate(bob);

        // Bridge Alice's tokens - use actual balance which includes accrued interest
        uint256 aliceBalance = sepoliaToken.balanceOf(alice);
        _bridgeTokensForUser(alice, aliceBalance);

        // Verify Alice's interest rate on destination
        uint256 aliceRemoteRate = arbSepoliaToken.getUserInterestRate(alice);
        assertEq(aliceRemoteRate, aliceInterestRate, "Alice's interest rate not preserved");

        // Bridge Bob's tokens - use actual balance
        vm.selectFork(sepoliaFork);
        uint256 bobBalance = sepoliaToken.balanceOf(bob);
        _bridgeTokensForUser(bob, bobBalance);

        // Verify Bob's interest rate on destination
        uint256 bobRemoteRate = arbSepoliaToken.getUserInterestRate(bob);
        assertEq(bobRemoteRate, bobInterestRate, "Bob's interest rate not preserved");
    }

    /**
     * @notice Internal helper to bridge tokens for a specific user
     * @param _user The address of the user bridging tokens
     * @param _amount The amount of tokens to bridge
     */
    function _bridgeTokensForUser(address _user, uint256 _amount) internal {
        vm.selectFork(sepoliaFork);
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({token: address(sepoliaToken), amount: _amount});
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(_user),
            data: "",
            tokenAmounts: tokenAmounts,
            feeToken: sepoliaNetworkDetails.linkAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV2({gasLimit: 500_000, allowOutOfOrderExecution: false}))
        });
        uint256 fee =
            IRouterClient(sepoliaNetworkDetails.routerAddress).getFee(arbSepoliaNetworkDetails.chainSelector, message);
        ccipLocalSimulatorFork.requestLinkFromFaucet(_user, fee);
        vm.startPrank(_user);
        IERC20(sepoliaNetworkDetails.linkAddress).approve(sepoliaNetworkDetails.routerAddress, fee);
        IERC20(address(sepoliaToken)).approve(sepoliaNetworkDetails.routerAddress, _amount);
        IRouterClient(sepoliaNetworkDetails.routerAddress).ccipSend(arbSepoliaNetworkDetails.chainSelector, message);
        vm.stopPrank();

        ccipLocalSimulatorFork.switchChainAndRouteMessage(arbSepoliaFork);
    }

    /**
     * @notice Fuzz test for bridging various token amounts
     * @param depositAmount The random amount to deposit and bridge
     */
    function testBridgeWithFuzzedAmount(uint256 depositAmount) public {
        // Bound the deposit to reasonable values
        depositAmount = bound(depositAmount, 1e4, 10 ether);

        vm.selectFork(sepoliaFork);
        vm.deal(user, depositAmount);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: depositAmount}();

        uint256 balanceBefore = sepoliaToken.balanceOf(user);
        assertEq(balanceBefore, depositAmount, "Initial balance incorrect");

        bridgeTokens(
            depositAmount,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        uint256 remoteBalance = arbSepoliaToken.balanceOf(user);
        assertGe(remoteBalance, depositAmount, "Bridge amount not received");
    }

    /**
     * @notice Verifies that no value is lost during a round-trip bridge
     * @dev Accounts for interest accrual ensuring final balance >= initial balance
     */
    function testRoundTripPreservesValue() public {
        vm.selectFork(sepoliaFork);
        vm.deal(user, SEND_VALUE);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: SEND_VALUE}();

        uint256 initialBalance = sepoliaToken.balanceOf(user);
        uint256 initialInterestRate = sepoliaToken.getUserInterestRate(user);

        // Bridge to Arbitrum
        bridgeTokens(
            SEND_VALUE,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        // Wait some time on Arbitrum
        vm.selectFork(arbSepoliaFork);
        vm.warp(block.timestamp + 1 hours);
        uint256 arbBalance = arbSepoliaToken.balanceOf(user);

        // Bridge back to Sepolia
        bridgeTokens(
            arbBalance,
            arbSepoliaFork,
            sepoliaFork,
            arbSepoliaNetworkDetails,
            sepoliaNetworkDetails,
            arbSepoliaToken,
            sepoliaToken
        );

        // Verify final balance is >= initial (due to interest)
        uint256 finalBalance = sepoliaToken.balanceOf(user);
        assertGe(finalBalance, initialBalance, "Value lost in round trip");

        // Verify interest rate is still the same
        uint256 finalInterestRate = sepoliaToken.getUserInterestRate(user);
        assertEq(finalInterestRate, initialInterestRate, "Interest rate changed in round trip");
    }

    /**
     * @notice Verifies that attempting to bridge with zero balance reverts
     * @dev Expects a revert when trying to send a CCIP message with 0 tokens (if logic dictates) or insufficient balance
     */
    function testBridgeZeroBalanceReverts() public {
        vm.selectFork(sepoliaFork);

        // User has no tokens
        uint256 balance = sepoliaToken.balanceOf(user);
        assertEq(balance, 0, "User should have zero balance");

        // Attempting to bridge should fail (router will revert on zero amount)
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({token: address(sepoliaToken), amount: 1});
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(user),
            data: "",
            tokenAmounts: tokenAmounts,
            feeToken: sepoliaNetworkDetails.linkAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV2({gasLimit: 500_000, allowOutOfOrderExecution: false}))
        });

        uint256 fee =
            IRouterClient(sepoliaNetworkDetails.routerAddress).getFee(arbSepoliaNetworkDetails.chainSelector, message);
        ccipLocalSimulatorFork.requestLinkFromFaucet(user, fee);

        vm.startPrank(user);
        IERC20(sepoliaNetworkDetails.linkAddress).approve(sepoliaNetworkDetails.routerAddress, fee);
        IERC20(address(sepoliaToken)).approve(sepoliaNetworkDetails.routerAddress, 1);

        // This should revert because user has no tokens
        vm.expectRevert();
        IRouterClient(sepoliaNetworkDetails.routerAddress).ccipSend(arbSepoliaNetworkDetails.chainSelector, message);
        vm.stopPrank();
    }
}
