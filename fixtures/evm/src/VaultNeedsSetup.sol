// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

interface IERC20N {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
}

/// `Vault.sol`'s bug, behind a registration gate.
///
/// This fixture exists for one verdict: `inconclusive`. The generated harness only deploys, so
/// `deposit` reverts here before the attack is ever tried, and nothing is learned either way.
/// Reporting that as `refuted` would be a false negative wearing a clean result's clothes, which
/// is the easiest way for this tool to mislead someone.
///
/// Real protocols reach this path honestly — StakeDAO's RewardVault must be registered with its
/// ProtocolController before a deposit goes through — but a fixture keeps the test from depending
/// on a checkout of someone else's repository.
contract VaultNeedsSetup {
    IERC20N public immutable asset;
    uint256 public totalShares;
    mapping(address => uint256) public shares;
    bool public registered;

    constructor(IERC20N _asset) {
        asset = _asset;
    }

    /// The step the harness does not know to perform.
    function register() external {
        registered = true;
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
        require(registered, "vault not registered");
        minted = convertToShares(assets);
        asset.transferFrom(msg.sender, address(this), assets);
        shares[msg.sender] += minted;
        totalShares += minted;
    }

    function redeem(uint256 amount) external returns (uint256 paid) {
        require(registered, "vault not registered");
        paid = convertToAssets(amount);
        shares[msg.sender] -= amount;
        totalShares -= amount;
        asset.transfer(msg.sender, paid);
    }
}
