// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "../ITaxHandler.sol";

contract ZeroTax is ITaxHandler {
    function getTax(address, address, uint256) external pure returns (uint256) {
        return 0;
    }
}
