// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITaxHandler {
    /// @notice 返回从 amount 中应扣的税额（单位与 amount 一致）
    function getTax(address from, address to, uint256 amount) external view returns (uint256);
}
