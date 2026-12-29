// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20PF {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// The same two tokens at a fixed one-for-one rate, with no curve between them.
///
/// The contrast the ordering scan has to survive: nobody's trade moves the price, so being
/// sequenced first buys nothing and BloodBreaker must refute its own finding here. A scan that
/// reports an ordering advantage against every contract is reporting the archetype, not the code.
contract PoolFixed {
    IERC20PF public immutable tokenX;
    IERC20PF public immutable tokenY;

    constructor(IERC20PF _x, IERC20PF _y) {
        tokenX = _x;
        tokenY = _y;
    }

    function swapXY(uint256 amountIn) external returns (uint256 out) {
        out = amountIn;
        require(out > 0 && out < tokenY.balanceOf(address(this)), "no quote");
        tokenX.transferFrom(msg.sender, address(this), amountIn);
        tokenY.transfer(msg.sender, out);
    }

    function swapYX(uint256 amountIn) external returns (uint256 out) {
        out = amountIn;
        require(out > 0 && out < tokenX.balanceOf(address(this)), "no quote");
        tokenY.transferFrom(msg.sender, address(this), amountIn);
        tokenX.transfer(msg.sender, out);
    }
}
