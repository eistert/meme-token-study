// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IStage4Payout {
    /// @notice 仅 treasuryHandler 在 afterHook 内部可调用
    function payoutFromTreasury(address to, uint256 amount) external;
}
