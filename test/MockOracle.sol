// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract MockOracle {
    uint256 public weiPerEuro;
    uint256 public updatedAt;

    function setRate(uint256 _weiPerEuro, uint256 _updatedAt) external {
        weiPerEuro = _weiPerEuro;
        updatedAt = _updatedAt;
    }

    function getWeiPerEuro() external view returns (uint256, uint256) {
        return (weiPerEuro, updatedAt);
    }
}
