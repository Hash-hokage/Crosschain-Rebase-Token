// SPDX-License-Identifier: MIT

pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {RateLimiter} from "@ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol";

/**
 * @title ConfigurePool
 * @author Hash-hokage
 * @notice Foundry script to configure a CCIP token pool for cross-chain token transfers
 * @dev This script establishes the connection between a local token pool and its remote
 *      counterpart on another chain, including rate limiter configurations for both
 *      inbound and outbound transfers.
 */
contract ConfigurePool is Script {
    /**
     * @notice Configures the local token pool to recognize and interact with a remote chain's pool
     * @dev Applies chain updates to the local pool, enabling cross-chain token transfers.
     *      Rate limiters protect against excessive transfer volumes in either direction.
     * @param localPool The address of the token pool on the current chain to configure
     * @param remoteChainSelector The CCIP chain selector identifying the remote chain
     * @param remotePool The address of the corresponding token pool on the remote chain
     * @param remoteToken The address of the token contract on the remote chain
     * @param outboundRateLimiterIsEnabled Whether to enable rate limiting for outgoing transfers
     * @param outboundRateLimiterCapacity Maximum token bucket capacity for outbound transfers
     * @param outboundRateLimiterRate Token refill rate per second for outbound transfers
     * @param inboundRateLimiterIsEnabled Whether to enable rate limiting for incoming transfers
     * @param inboundRateLimiterCapacity Maximum token bucket capacity for inbound transfers
     * @param inboundRateLimiterRate Token refill rate per second for inbound transfers
     */
    function run(
        address localPool,
        uint64 remoteChainSelector,
        address remotePool,
        address remoteToken,
        bool outboundRateLimiterIsEnabled,
        uint128 outboundRateLimiterCapacity,
        uint128 outboundRateLimiterRate,
        bool inboundRateLimiterIsEnabled,
        uint128 inboundRateLimiterCapacity,
        uint128 inboundRateLimiterRate
    ) public {
        vm.startBroadcast();
        TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1);
        bytes memory remotePoolAddress = abi.encode(remotePool);
        chainsToAdd[0] = TokenPool.ChainUpdate({
            remoteChainSelector: remoteChainSelector,
            allowed: true,
            remotePoolAddress: remotePoolAddress,
            remoteTokenAddress: abi.encode(remoteToken),
            outboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: outboundRateLimiterIsEnabled,
                capacity: outboundRateLimiterCapacity,
                rate: outboundRateLimiterRate
            }),
            inboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: inboundRateLimiterIsEnabled,
                capacity: inboundRateLimiterCapacity,
                rate: inboundRateLimiterRate
            })
        });
        TokenPool(localPool).applyChainUpdates(chainsToAdd);
        vm.stopBroadcast();
    }
}
