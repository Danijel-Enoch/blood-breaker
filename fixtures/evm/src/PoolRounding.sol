// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20P {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// The same pool with one character changed: the quote rounds up instead of down.
///
/// Rounding toward the trader hands back a fraction of a unit on every swap, which is worth
/// nothing to anyone trading their own money and is worth taking in a loop to anyone who can
/// borrow the pool for the length of one transaction. This is the flash-loan fixture.
contract PoolRounding {
    IERC20P public immutable tokenX;
    IERC20P public immutable tokenY;

    constructor(IERC20P _x, IERC20P _y) {
        tokenX = _x;
        tokenY = _y;
    }

    function reserveX() public view returns (uint256) {
        return tokenX.balanceOf(address(this));
    }

    function reserveY() public view returns (uint256) {
        return tokenY.balanceOf(address(this));
    }

    function quote(uint256 amountIn, uint256 rIn, uint256 rOut) public pure returns (uint256) {
        uint256 den = rIn + amountIn;
        return ((rOut * amountIn) + den - 1) / den;
    }

    function swapXY(uint256 amountIn) external returns (uint256 out) {
        out = quote(amountIn, reserveX(), reserveY());
        require(out > 0 && out < reserveY(), "no quote");
        tokenX.transferFrom(msg.sender, address(this), amountIn);
        tokenY.transfer(msg.sender, out);
    }

    function swapYX(uint256 amountIn) external returns (uint256 out) {
        out = quote(amountIn, reserveY(), reserveX());
        require(out > 0 && out < reserveX(), "no quote");
        tokenY.transferFrom(msg.sender, address(this), amountIn);
        tokenX.transfer(msg.sender, out);
    }
}
