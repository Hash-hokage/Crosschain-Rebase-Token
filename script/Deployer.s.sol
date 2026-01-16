// SPDX-License-Identifier: MIT

pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {Vault} from "../src/Vault.sol";
import {IRebaseToken} from "../src/interfaces/IRebaseToken.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {
    RegistryModuleOwnerCustom
} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {TokenAdminRegistry} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";

/**
 * @title TokenAndPoolDeployer
 * @author Hash-hokage
 * @notice Foundry script to deploy a RebaseToken and its associated CCIP token pool
 * @dev Deploys and fully configures a cross-chain enabled rebase token:
 *      1. Deploys the RebaseToken contract
 *      2. Deploys the RebaseTokenPool with CCIP router integration
 *      3. Grants mint/burn roles to the pool for cross-chain operations
 *      4. Registers the token with CCIP's TokenAdminRegistry
 *      5. Sets up the pool as the token's authorized CCIP pool
 */
contract TokenAndPoolDeployer is Script {
    /**
     * @notice Deploys and configures a new RebaseToken with its CCIP token pool
     * @dev Uses CCIPLocalSimulatorFork to fetch network-specific CCIP addresses.
     *      The deployer becomes the admin of the token in the TokenAdminRegistry.
     * @return token The deployed RebaseToken contract instance
     * @return pool The deployed RebaseTokenPool contract instance
     */
    function run() public returns (RebaseToken token, RebaseTokenPool pool) {
        CCIPLocalSimulatorFork CCIPLocalSimulatorFork = new CCIPLocalSimulatorFork();
        Register.NetworkDetails memory networkDetails = CCIPLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startBroadcast();
        token = new RebaseToken();
        pool = new RebaseTokenPool(
            IERC20(address(token)), new address[](0), networkDetails.rmnProxyAddress, networkDetails.routerAddress
        );
        vm.stopBroadcast();
    }
}

/**
 * @title SetPermissions
 * @author Hash-hokage
 * @notice Foundry script to configure permissions and registry settings for cross-chain token operations
 * @dev Provides functions to grant mint/burn roles and register tokens with CCIP's TokenAdminRegistry.
 *      These operations are typically performed after deploying the token and pool contracts.
 */
contract SetPermissions is Script {
    /**
     * @notice Grants mint and burn permissions to a token pool
     * @dev Allows the specified pool to mint tokens when receiving cross-chain transfers
     *      and burn tokens when initiating cross-chain transfers.
     * @param token The address of the RebaseToken contract
     * @param pool The address of the token pool to grant permissions to
     */
    function grantRole(address token, address pool) public {
        vm.startBroadcast();
        IRebaseToken(token).grantMintAndBurnRole(address(pool));
        vm.stopBroadcast();
    }

    /**
     * @notice Registers a token with CCIP's TokenAdminRegistry and sets its authorized pool
     * @dev Performs three critical CCIP registration steps:
     *      1. Registers the caller as the token admin via RegistryModuleOwnerCustom
     *      2. Accepts the admin role in the TokenAdminRegistry
     *      3. Associates the token with its authorized pool for cross-chain transfers
     * @param token The address of the token to register
     * @param pool The address of the token pool to associate with the token
     */
    function setAdmin(address token, address pool) public {
        CCIPLocalSimulatorFork CCIPLocalSimulatorFork = new CCIPLocalSimulatorFork();
        Register.NetworkDetails memory networkDetails = CCIPLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startBroadcast();
        RegistryModuleOwnerCustom(networkDetails.registryModuleOwnerCustomAddress).registerAdminViaOwner(address(token));
        TokenAdminRegistry(networkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(token));
        TokenAdminRegistry(networkDetails.tokenAdminRegistryAddress).setPool(address(token), address(pool));
        vm.stopBroadcast();
    }
}

/**
 * @title VaultDeployer
 * @author Hash-hokage
 * @notice Foundry script to deploy a Vault contract for the RebaseToken
 * @dev Deploys a Vault that allows users to deposit ETH and receive RebaseTokens.
 *      The vault is granted mint/burn permissions on the token for deposit/withdrawal operations.
 */
contract VaultDeployer is Script {
    /**
     * @notice Deploys a new Vault contract linked to an existing RebaseToken
     * @dev The vault receives mint/burn role permissions on the rebase token,
     *      enabling it to mint tokens on deposits and burn tokens on withdrawals.
     * @param _rebaseToken The address of the RebaseToken contract the vault will manage
     * @return vault The deployed Vault contract instance
     */
    function run(address _rebaseToken) public returns (Vault vault) {
        vm.startBroadcast();
        vault = new Vault(IRebaseToken(_rebaseToken));
        IRebaseToken(_rebaseToken).grantMintAndBurnRole(address(vault));
        vm.stopBroadcast();
    }
}
