// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// 国库销毁接口
// 主币对国库开放的销毁入口
interface IStage3Burnable {
    function burnFromTreasury(uint256 amount) external;
}
