# Cross-chain Rebase Token

1. A protocol that allows users to deposit into a vault and in return, receive rebase tokens that represent thier underlying balance.

2.  Rebase token -> balanceOf fucntion is dynamic to show the chaning balance with time.
    - Balance increases linearly with time.
    - mint tokens to our users anytime they perform an action (minting, burning, transferring.. bridging)

3. Interest rate
    - Individually set an interest rate based on a global interest rate of the protocol at the time the user deposits into the vault.
    - This global interest rate can only decrease to incentivise/reward eraly adopters
    - increase token adoption