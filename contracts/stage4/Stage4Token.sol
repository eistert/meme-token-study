// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../stage3/Stage3Token.sol";
// 顶部 import 新接口
import {IStage4Payout} from "./IStage4Payout.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";

contract Stage4Token is
    Stage3Token,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable,
    IStage4Payout
{
    mapping(address => bool) public blacklist;

    event SetBlacklist(address indexed who, bool value);

    // 仅在 afterHook 调用期间为 true
    bool private _inAfterHook;

    // 新增/替换 initialize：覆盖父类并在一次初始化中把所有父合约都 init 掉
    function initialize(
        string memory name_,
        string memory symbol_,
        uint256 initSupply
    ) public override(Stage3Token) initializer {
        Stage3Token.initialize(name_, symbol_, initSupply); // 调父类的 initialize
        __Pausable_init();
        __ReentrancyGuard_init();
    }

    // --- 管理 ---
    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function setBlacklist(address who, bool v) external onlyOwner {
        blacklist[who] = v;
        emit SetBlacklist(who, v);
    }

    // --- 外部函数加防重入 & 暂停保护 ---
    function transfer(
        address to,
        uint256 amount
    )
        public
        override(ERC20Upgradeable)
        whenNotPaused
        nonReentrant
        returns (bool)
    {
        return super.transfer(to, amount);
    }

    function transferFrom(
        address from,
        address to,
        uint256 amount
    )
        public
        override(ERC20Upgradeable)
        whenNotPaused
        nonReentrant
        returns (bool)
    {
        return super.transferFrom(from, to, amount);
    }

    // --- 在核心流转入口加入黑名单检查 ---
    function _update(
        address from,
        address to,
        uint256 value
    ) internal override {
        // --- 黑名单 ---
        if (from != address(0)) require(!blacklist[from], "blacklisted");
        if (to != address(0)) require(!blacklist[to], "blacklisted");

        // --- 开盘保护（沿用 Stage3 语义） ---
        if (uniswapV2Pair == address(0)) {
            if (from != address(0) && to != address(0)) {
                require(from == owner() || to == owner(), "trading not opened");
            }
        }

        // --- 反鲸鱼：仅从池子买入时检查“买后余额” ---
        if (limited && from == uniswapV2Pair && to != address(0)) {
            uint256 newBal = balanceOf(to) + value;
            require(
                newBal >= minHolding && newBal <= maxHolding,
                "holding out of range"
            );
        }

        // --- before-hook ---
        if (treasuryHandler != address(0)) {
            ITreasuryHandler(treasuryHandler).beforeTransferHandler(
                from,
                to,
                value
            );
        }

        // --- 扣税：tax -> 国库地址，value 净额 ---
        uint256 tax = 0;
        if (
            taxHandler != address(0) &&
            treasuryHandler != address(0) &&
            value > 0
        ) {
            tax = ITaxHandler(taxHandler).getTax(from, to, value);
            if (tax > 0) {
                // 直接 from -> treasuryHandler 记账两步等价，这里走两次 update 便于事件观测
                super._update(from, address(this), tax);
                super._update(address(this), treasuryHandler, tax);
                value -= tax;
            }
        }

        // --- 净额转账 ---
        super._update(from, to, value);

        // --- after-hook（开窗，允许国库在钩子里通过 payout 通道发放） ---
        if (treasuryHandler != address(0) && tax > 0) {
            _inAfterHook = true;
            ITreasuryHandler(treasuryHandler).afterTransferHandler(
                from,
                to,
                value,
                tax
            );
            _inAfterHook = false;
        }
    }

    // ---- 仅供国库在 afterHook 内调用的发放通道（不加 nonReentrant） ----
    function payoutFromTreasury(address to, uint256 amount) external override {
        require(msg.sender == treasuryHandler, "only treasury");
        require(_inAfterHook, "only during hook");
        // 直接走底层记账，不触发外层 nonReentrant
        super._update(treasuryHandler, to, amount);
    }

    // ---- 在 Stage3Token 的 _update 流程里包裹 afterHook（设置开窗标志） ----
    // 在 Stage3Token.sol 末尾的 after-hook 调用处，改为以下模式（如果你用的是我之前给的 Stage3 版本，在 Stage4 里再覆写一层也可以）：
    function _afterHook(
        address from,
        address to,
        uint256 value,
        uint256 tax
    ) internal {
        if (treasuryHandler != address(0) && tax > 0) {
            _inAfterHook = true;
            ITreasuryHandler(treasuryHandler).afterTransferHandler(
                from,
                to,
                value,
                tax
            );
            _inAfterHook = false;
        }
    }
}
