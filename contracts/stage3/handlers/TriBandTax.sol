// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../ITaxHandler.sol";

contract TriBandTax is ITaxHandler {
    address public immutable pair;
    uint16 public immutable buyBps;
    uint16 public immutable sellBps;
    uint16 public immutable transferBps;
    mapping(address => bool) public exempt;

    event SetExempt(address indexed who, bool isExempt);

    constructor(address pair_, uint16 buy_, uint16 sell_, uint16 transfer_) {
        require(
            buy_ <= 10000 && sell_ <= 10000 && transfer_ <= 10000,
            "bps>10000"
        );
        
        pair = pair_;
        buyBps = buy_;
        sellBps = sell_;
        transferBps = transfer_;
    }

    function setExempt(address who, bool v) external {
        exempt[who] = v;
        emit SetExempt(who, v);
    }

    function getTax(
        address from,
        address to,
        uint256 amount
    ) external view returns (uint256) {
        if (exempt[from] || exempt[to]) return 0;
        if (from == pair) return (amount * buyBps) / 10000; // buy
        if (to == pair) return (amount * sellBps) / 10000; // sell
        return (amount * transferBps) / 10000; // transfer
    }
}
