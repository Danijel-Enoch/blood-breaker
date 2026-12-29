// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// A deliberately vulnerable ERC-4626-shaped vault, used as the BloodBreaker test fixture.
/// Two planted bugs: a deposit may mint zero shares, and there is no virtual share offset, so
/// the first depositor can donate into the vault and confiscate the next deposit.
contract Vault {
    IERC20 public immutable asset;
    uint256 public totalShares;
    mapping(address => uint256) public shares;

    constructor(IERC20 _asset) {
        asset = _asset;
    }

    function totalAssets() public view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function convertToShares(uint256 assets) public view returns (uint256) {
        uint256 supply = totalShares;
        if (supply == 0) return assets;
        return (assets * supply) / totalAssets();
    }

    function convertToAssets(uint256 shares_) public view returns (uint256) {
        uint256 supply = totalShares;
        if (supply == 0) return 0;
        return (shares_ * totalAssets()) / supply;
    }

    function deposit(uint256 assets) external returns (uint256 minted) {
        minted = convertToShares(assets);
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
