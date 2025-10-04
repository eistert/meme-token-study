// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title MemeStage1Token - 开盘保护 + 反鲸鱼 + 可燃烧 的极简 ERC20
contract MemeStage1Token {
    // ==== 基础 ERC20 ====
    string public name = "MemeStage1";
    string public symbol = "MS1";
    uint8  public immutable decimals = 18;

    uint256 public totalSupply;
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    // ==== 拥有者 ====
    address public owner;
    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }

    // ==== 开盘 & 反鲸鱼 ====
    address public uniswapV2Pair;      // 设定后视为“开盘”
    bool    public limited;            // 是否启用买入限仓（只对 from==pair 生效）
    uint256 public minHolding;         // 单地址持仓下限（买入后）
    uint256 public maxHolding;         // 单地址持仓上限（买入后）

    constructor(uint256 initSupply) {
        owner = msg.sender;
        _mint(owner, initSupply);
    }

    // ==== owner 操作 ====
    function setUniswapV2Pair(address pair_) external onlyOwner {
        uniswapV2Pair = pair_;
    }

    function setLimits(bool limited_, uint256 minHolding_, uint256 maxHolding_) external onlyOwner {
        require(minHolding_ <= maxHolding_, "min>max");
        limited = limited_;
        minHolding = minHolding_;
        maxHolding = maxHolding_;
    }

    // ==== ERC20 外部接口 ====
    function balanceOf(address account) public view returns (uint256) {
        return _balances[account];
    }

    function allowance(address owner_, address spender) public view returns (uint256) {
        return _allowances[owner_][spender];
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        _approve(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 cur = _allowances[from][msg.sender];
        require(cur >= amount, "allowance");
        unchecked { _approve(from, msg.sender, cur - amount); }
        _transfer(from, to, amount);
        return true;
    }

    /// @notice 自燃（销毁）——基础通缩手段
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }

    // ==== 内部逻辑 ====
    function _transfer(address from, address to, uint256 amount) internal {
        require(from != address(0) && to != address(0), "zero addr");
        // 开盘保护：未设交易对前，仅允许 owner 相关转账（owner->X 或 X->owner）
        if (uniswapV2Pair == address(0)) {
            require(from == owner || to == owner, "trading not opened");
        }

        _balances[from] -= amount; // ^0.8 带溢出检查
        _balances[to]   += amount;

        // 反鲸鱼：仅在“从交易对买入”时检查买家持仓区间
        if (limited && from == uniswapV2Pair) {
            uint256 bal = _balances[to];
            require(bal >= minHolding && bal <= maxHolding, "holding out of range");
        }

        emit Transfer(from, to, amount);
    }

    function _mint(address to, uint256 amount) internal {
        require(to != address(0), "zero addr");
        totalSupply += amount;
        _balances[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function _burn(address from, uint256 amount) internal {
        require(from != address(0), "zero addr");
        _balances[from] -= amount;
        totalSupply -= amount;
        emit Transfer(from, address(0), amount);
    }

    function _approve(address owner_, address spender, uint256 amount) internal {
        require(owner_ != address(0) && spender != address(0), "zero addr");
        _allowances[owner_][spender] = amount;
        emit Approval(owner_, spender, amount);
    }
}
