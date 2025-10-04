// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {ITaxHandler} from "./ITaxHandler.sol";

contract Stage2Token is ERC20Upgradeable, OwnableUpgradeable, UUPSUpgradeable {
    // === 可配置策略与地址 ===
    address public taxHandler; // 税策略合约（实现 ITaxHandler）
    address public feeRecipient; // 税款接收地址

    // === 开盘/反鲸鱼（与 Stage1 一致） ===
    address public uniswapV2Pair; // 未设置即视为“未开盘”
    bool public limited;
    uint256 public minHolding;
    uint256 public maxHolding;

    // === 预留存储槽，方便未来追加变量（升级安全） ===
    uint256[44] private __gap;

    // === initializer 代替构造函数 ===
    function initialize(
        string memory name_,
        string memory symbol_,
        uint256 initSupply,
        address feeRecipient_
    ) public initializer {
        __ERC20_init(name_, symbol_);
        __Ownable_init(msg.sender); // OZ v5：可传初始 owner
        __UUPSUpgradeable_init();

        require(feeRecipient_ != address(0), "feeRecipient=0");
        feeRecipient = feeRecipient_;

        _mint(msg.sender, initSupply);
    }

    // === UUPS 升级授权（onlyOwner） ===
    function _authorizeUpgrade(address newImpl) internal override onlyOwner {}

    // === 管理操作： onlyOwner 收口 ===
    function setTaxHandler(address h) external onlyOwner {
        taxHandler = h;
    }

    function setFeeRecipient(address r) external onlyOwner {
        require(r != address(0), "r=0");
        feeRecipient = r;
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

    // === 代币转账核心 （OZ v5 用 _update；若你用 v4，则改为 override _transfer） ===
    function _update(
        address from,
        address to,
        uint256 value
    ) internal override {
        // 1) 开盘保护
        if (uniswapV2Pair == address(0)) {
            // 仅允许 owner 相关转账
            if (from != address(0) && to != address(0)) {
                require(from == owner() || to == owner(), "trading not opened");
            }
        }

        // 2) 反鲸鱼：仅“从交易对买入”时检查
        if (limited && from == uniswapV2Pair && to != address(0)) {
            uint256 newBal = balanceOf(to) + value;
            require(
                newBal >= minHolding && newBal <= maxHolding,
                "holding out of range"
            );
        }

        // 3) 税：先把税转到 feeRecipient，再把净额给收款人
        uint256 tax;
        if (
            taxHandler != address(0) && feeRecipient != address(0) && value > 0
        ) {
            tax = ITaxHandler(taxHandler).getTax(from, to, value);
            if (tax > 0) {
                super._update(from, feeRecipient, tax);
                value -= tax;
            }
        }

        super._update(from, to, value);
    }
}
