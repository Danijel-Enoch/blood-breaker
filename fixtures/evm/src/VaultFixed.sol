// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20F {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// The patched vault: the same code with both mitigations in place. BloodBreaker must refute
/// its own attack against this one, or the tool is useless.
contract VaultFixed {
    IERC20F public immutable asset;
    uint256 public totalShares;
    mapping(address => uint256) public shares;

    constructor(IERC20F _asset) {
        asset = _asset;
    }

    function totalAssets() public view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    // Virtual share/asset offset, plus a revert when a deposit would mint nothing.
    function convertToShares(uint256 assets) public view returns (uint256) {
        return (assets * (totalShares + 1)) / (totalAssets() + 1);
    }

    function convertToAssets(uint256 shares_) public view returns (uint256) {
        return (shares_ * (totalAssets() + 1)) / (totalShares + 1);
    }

    function deposit(uint256 assets) external returns (uint256 minted) {
        minted = convertToShares(assets);
        require(minted > 0, "zero shares");
        asset.transferFrom(msg.sender, address(this), assets);
        shares[msg.sender] += minted;
        totalShares += minted;
    }

    function redeem(uint256 amount) external returns (uint256 paid) {
        paid = convertToAssets(amount);
        shares[msg.sender] -= amount;
        totalShares -= amount;
        asset.transfer(msg.sender, paid);
    }
}
