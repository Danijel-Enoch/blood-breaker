// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20CF {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// The patched curve: it walks back down exactly the steps it walked up. BloodBreaker must
/// refute its own round-trip attack against this one, or the bonding archetype is decoration.
contract CurveFixed {
    IERC20CF public immutable asset;
    uint256 public sold;
    mapping(address => uint256) public tokens;

    constructor(IERC20CF _asset) {
        asset = _asset;
    }

    function priceAt(uint256 i) public pure returns (uint256) {
        return i + 1;
    }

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
        // The mirror of `buy`: the same steps, in reverse.
        uint256 refund = cost(sold - n, n);
        sold -= n;
        tokens[msg.sender] -= n;
        asset.transfer(msg.sender, refund);
    }
}
