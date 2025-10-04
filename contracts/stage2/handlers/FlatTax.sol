// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "../ITaxHandler.sol";

/// @notice 固定税率（bps：万分制），例如 300 = 3%
contract FlatTax is ITaxHandler {
    uint16 public immutable bps; // 0~10000

    constructor(uint16 _bps) {
        require(_bps <= 10_000, "bps>10000");
        bps = _bps;
    }

    function getTax(address, address, uint256 amount) external view returns (uint256) {
        return (amount * bps) / 10_000;
    }
}
