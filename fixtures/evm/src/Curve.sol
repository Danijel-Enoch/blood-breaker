// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20C {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// A deliberately vulnerable launchpad bonding curve, used as the BloodBreaker test fixture.
///
/// The planted bug is one index: `sell` refunds from one step higher up the curve than `buy`
/// charged, so every round trip comes back with more than it left with.
contract Curve {
    IERC20C public immutable asset;
    uint256 public sold;
    mapping(address => uint256) public tokens;

    constructor(IERC20C _asset) {
        asset = _asset;
    }

    /// Price of the i-th token, one-indexed so the first token is not free.
    function priceAt(uint256 i) public pure returns (uint256) {
        return i + 1;
    }

    /// What `n` tokens cost when the curve stands at `from`.
    function cost(uint256 from, uint256 n) public pure returns (uint256 total) {
        for (uint256 k = 0; k < n; k++) {
            total += priceAt(from + k);
        }
    }

    function buy(uint256 n) external {
        uint256 price = cost(sold, n);
        asset.transferFrom(msg.sender, address(this), price);
        sold += n;
        tokens[msg.sender] += n;
    }

    function sell(uint256 n) external {
        require(n <= tokens[msg.sender], "not held");
        // The bug: coming down the curve starts one step above where going up ended.
        uint256 refund = cost(sold - n + 1, n);
        sold -= n;
        tokens[msg.sender] -= n;
        asset.transfer(msg.sender, refund);
    }
}
