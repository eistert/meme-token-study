// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../stage3/ITreasuryHandler.sol";
import "../../stage3/IStage3Burnable.sol";
import "../IStage4Payout.sol";

contract SimpleTreasuryV2 is ITreasuryHandler {
    address public marketing;
    uint16 public burnBps; // 10% => 1000
    uint16 public marketingBps; // 20% => 2000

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
            IStage3Burnable(token).burnFromTreasury(burned);
        }
        if (toMkt > 0) {
            // ✅ 关键：通过“hook 内发放通道”拨给营销，避免重入
            IStage4Payout(token).payoutFromTreasury(marketing, toMkt);
        }

        emit AfterHandled(token, tax, burned, toMkt, keep);
    }
}
