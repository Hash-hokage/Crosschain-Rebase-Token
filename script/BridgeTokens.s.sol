// SPDX-License-Identifier: MIT

pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {IRouterClient} from "@ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";
import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";

/**
 * @title BridgeToken
 * @author Hash-hokage
 * @notice Foundry script to bridge tokens cross-chain using Chainlink CCIP
 * @dev This script constructs a CCIP message and sends tokens to a destination chain.
 *      It handles fee calculation, token approvals, and message dispatch via the CCIP router.
 */
contract BridgeToken is Script {
    /**
     * @notice Bridges tokens from the source chain to a destination chain via CCIP
     * @dev Constructs a CCIP cross-chain message and sends it through the router.
     *      The caller must have sufficient token balance and LINK for fees.
     * @param recieverAddress The address on the destination chain that will receive the tokens
     * @param destinationChainSelector The CCIP chain selector identifying the destination chain
     * @param tokenToSendAddress The address of the ERC20 token to bridge
     * @param linkTokenAddress The address of the LINK token used to pay CCIP fees
     * @param amountToSend The amount of tokens to bridge (in wei)
     * @param routerAddress The address of the CCIP router contract on the source chain
     */
    function run(
        address recieverAddress,
        uint64 destinationChainSelector,
        address tokenToSendAddress,
        address linkTokenAddress,
        uint256 amountToSend,
        address routerAddress
    ) public {
        vm.startBroadcast();
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({token: tokenToSendAddress, amount: amountToSend});
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(recieverAddress),
            data: "",
            tokenAmounts: tokenAmounts,
            feeToken: linkTokenAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 0}))
        });
        uint256 ccipFee = IRouterClient(routerAddress).getFee(destinationChainSelector, message);
        IERC20(linkTokenAddress).approve(routerAddress, ccipFee);
        IERC20(tokenToSendAddress).approve(routerAddress, amountToSend);
        IRouterClient(routerAddress).ccipSend(destinationChainSelector, message);
        vm.stopBroadcast();
    }
}
