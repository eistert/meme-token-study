// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../ITreasuryHandler.sol";
import "../IStage3Burnable.sol";

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
}

// 国库处理：收到税后 10% 销毁、20% 打营销，其余留存
contract SimpleTreasury is ITreasuryHandler {
    address public marketing;
    uint16 public burnBps; // e.g. 1000 = 10%
    uint16 public marketingBps; // e.g. 2000 = 20%

    event AfterHandled(
        address indexed token,
        uint256 tax,
        uint256 burned,
        uint256 toMarketing,
        uint256 retained
    );

    constructor(address marketing_, uint16 burnBps_, uint16 marketingBps_) {
        require(marketing_ != address(0), "mk=0");
        require(burnBps_ + marketingBps_ <= 10000, "sum>10000");
        marketing = marketing_;
        burnBps = burnBps_;
        marketingBps = marketingBps_;
    }

    function beforeTransferHandler(address, address, uint256) external {}

    function afterTransferHandler(
        address,
        address,
        uint256,
        uint256 tax
    ) external {
        if (tax == 0) return;
        address token = msg.sender;

        uint256 burned = (tax * burnBps) / 10000;
        uint256 toMkt = (tax * marketingBps) / 10000;
        uint256 keep = tax - burned - toMkt;

        if (burned > 0) {
            IStage3Burnable(token).burnFromTreasury(burned); // 正确销毁（减 totalSupply）
        }

        if (toMkt > 0) {
            IERC20Minimal(token).transfer(marketing, toMkt); // 国库自己转出到营销钱包
        }

        emit AfterHandled(token, tax, burned, toMkt, keep);
    }
}
