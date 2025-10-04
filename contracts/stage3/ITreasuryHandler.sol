// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITreasuryHandler {
    function beforeTransferHandler(
        address from,
        address to,
        uint256 amount
    ) external;

    function afterTransferHandler(
        address from,
        address to,
        uint256 amount,
        uint256 tax
    ) external;
}
