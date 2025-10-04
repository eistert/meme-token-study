// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../stage3/ITreasuryHandler.sol";

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
}

contract MaliciousTreasury is ITreasuryHandler {
    address public victimToken;
    address public attackTarget; // 我们用于重入时的收款地址
    uint256 public reenterAmount;

    constructor(address _attackTarget, uint256 _amount) {
        attackTarget = _attackTarget;
        reenterAmount = _amount;
    }

    function beforeTransferHandler(address, address, uint256) external {
        victimToken = msg.sender; // 记录 token 地址
    }

    function afterTransferHandler(address, address, uint256, uint256) external {
        // 试图在 after 回调中再对 token 发起一次转账，模拟重入
        // 从 treasury 自己把钱转给 attackTarget
        IERC20Minimal(victimToken).transfer(attackTarget, reenterAmount);
    }
}
