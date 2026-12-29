// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20P {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// A constant-product pool, written correctly.
///
/// There is no planted bug here, and that is the point of this fixture. The ordering advantage
/// BloodBreaker finds against it is not a defect to be fixed — it is what a price that depends on
/// who trades first costs the people trading. `CurveFixed.sol` is a patch; this has nothing to
/// patch.
contract Pool {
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
        return (rOut * amountIn) / (rIn + amountIn);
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
