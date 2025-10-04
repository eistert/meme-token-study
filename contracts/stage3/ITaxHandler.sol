// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITaxHandler {
    function getTax(
        address from,
        address to,
        uint256 amount
    ) external view returns (uint256);
}
