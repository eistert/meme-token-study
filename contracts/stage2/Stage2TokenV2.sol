// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Stage2Token.sol";

contract Stage2TokenV2 is Stage2Token {
    // 仅追加方法/事件，不调整已有状态变量顺序
    function version() external pure returns (string memory) {
        return "v2";
    }

    // 举例：新增一个便捷自燃函数
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }
}
