// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

import "./ITaxHandler.sol";
import "./ITreasuryHandler.sol";
import "./IStage3Burnable.sol";

contract Stage3Token is
    ERC20Upgradeable,
    OwnableUpgradeable,
    UUPSUpgradeable,
    IStage3Burnable
{
    address public taxHandler; // ITaxHandler
    address public treasuryHandler; // ITreasuryHandler
    address public uniswapV2Pair; // 供买/卖识别 & 可沿用反鲸鱼
    bool public limited;
    uint256 public minHolding;
    uint256 public maxHolding;

    uint256[44] private __gap;

    function initialize(
        string memory name_,
        string memory symbol_,
        uint256 initSupply
    ) public virtual initializer {
        __ERC20_init(name_, symbol_);
        __Ownable_init(msg.sender);
        __UUPSUpgradeable_init();
        _mint(msg.sender, initSupply);
    }

    function _authorizeUpgrade(address) internal override onlyOwner {}

    // ==== 管理 ====
    function setTaxHandler(address h) external onlyOwner {
        taxHandler = h;
    }

    function setTreasuryHandler(address h) external onlyOwner {
        treasuryHandler = h;
    }

    function setUniswapV2Pair(address p) external onlyOwner {
        uniswapV2Pair = p;
    }

    function setLimits(bool l, uint256 minH, uint256 maxH) external onlyOwner {
        require(minH <= maxH, "min>max");
        limited = l;
        minHolding = minH;
        maxHolding = maxH;
    }

    // 仅国库可调用的销毁（确保总量正确减少）
    function burnFromTreasury(uint256 amount) external override {
        require(msg.sender == treasuryHandler, "only treasury");
        _burn(treasuryHandler, amount); // ✅ 从国库地址余额烧（税已经在这里）
    }

    // === 核心转账流程：before -> 扣税入库 -> 净额转账 -> after ===
    function _update(
        address from,
        address to,
        uint256 value
    ) internal virtual override {
        // 开盘保护（未设 pair 前，仅允许 owner 相关流转）
        if (uniswapV2Pair == address(0)) {
            if (from != address(0) && to != address(0)) {
                require(from == owner() || to == owner(), "trading not opened");
            }
        }

        // 反鲸鱼（可选）：仅从池子买入时检查“买后余额”
        if (limited && from == uniswapV2Pair && to != address(0)) {
            uint256 newBal = balanceOf(to) + value;
            require(
                newBal >= minHolding && newBal <= maxHolding,
                "holding out of range"
            );
        }

        // before-hook
        if (treasuryHandler != address(0)) {
            ITreasuryHandler(treasuryHandler).beforeTransferHandler(
                from,
                to,
                value
            );
        }

        // 扣税
        uint256 tax = 0;
        if (
            taxHandler != address(0) &&
            treasuryHandler != address(0) &&
            value > 0
        ) {
            tax = ITaxHandler(taxHandler).getTax(from, to, value);
            if (tax > 0) {
                super._update(from, address(this), tax); // 税先进入 token 合约
                super._update(address(this), treasuryHandler, tax); // 再转给国库地址
                value -= tax;
            }
        }

        // 净额转账
        super._update(from, to, value);

        // after-hook（让国库立即拆分税收）
        if (treasuryHandler != address(0) && tax > 0) {
            ITreasuryHandler(treasuryHandler).afterTransferHandler(
                from,
                to,
                value,
                tax
            );
        }
    }
}
