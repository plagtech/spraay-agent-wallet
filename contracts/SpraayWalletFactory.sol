// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import "./interfaces/ISpraayWalletFactory.sol";
import "./SpraayAgentWallet.sol";

/**
 * @title SpraayWalletFactory
 * @author plagtech (Spraay)
 * @notice Factory for deploying Spraay Agent Wallets on Base.
 *
 *  Mirrors the AGW factory pattern:
 *  - Uses CREATE2 for deterministic wallet addresses
 *  - Minimal proxy (EIP-1167 clone) for gas-efficient deployment
 *  - Registry of all deployed wallets
 *  - Spraay gateway can call this to provision wallets for agents
 *
 *  Deployment cost for each new wallet is ~$0.01-0.05 on Base
 *  thanks to minimal proxy pattern (just 45 bytes of bytecode).
 */
contract SpraayWalletFactory is ISpraayWalletFactory {
    // ──────────────────────────────────────────────
    //  Storage
    // ──────────────────────────────────────────────

    /// @notice The implementation contract all proxies delegate to
    address public immutable walletImplementation;

    /// @notice Registry of all deployed wallets
    address[] private _wallets;
    mapping(address => bool) private _isWallet;

    /// @notice Spraay admin (can update config)
    address public admin;

    /// @notice Whether provisioning is paused
    bool public paused;

    // ──────────────────────────────────────────────
    //  Events
    // ──────────────────────────────────────────────

    event AdminChanged(address indexed oldAdmin, address indexed newAdmin);
    event Paused(bool isPaused);

    // ──────────────────────────────────────────────
    //  Modifiers
    // ──────────────────────────────────────────────

    modifier onlyAdmin() {
        require(msg.sender == admin, "SWF: not admin");
        _;
    }

    modifier whenNotPaused() {
        require(!paused, "SWF: paused");
        _;
    }

    // ──────────────────────────────────────────────
    //  Constructor
    // ──────────────────────────────────────────────

    constructor() {
        admin = msg.sender;

        // Deploy the implementation contract (used as template for clones)
        walletImplementation = address(new SpraayAgentWallet());
    }

    // ──────────────────────────────────────────────
    //  Wallet creation
    // ──────────────────────────────────────────────

    /// @inheritdoc ISpraayWalletFactory
    function createWallet(
        address owner,
        string calldata agentId,
        string calldata agentType,
        bytes32 salt
    ) external override whenNotPaused returns (address wallet) {
        require(owner != address(0), "SWF: zero owner");

        // Combine owner + salt for unique deterministic address
        bytes32 finalSalt = keccak256(abi.encodePacked(owner, salt));

        // Deploy minimal proxy (EIP-1167 clone)
        wallet = _deployClone(walletImplementation, finalSalt);

        // Initialize the wallet
        SpraayAgentWallet(payable(wallet)).initialize(owner, agentId, agentType);

        // Register in the factory
        _wallets.push(wallet);
        _isWallet[wallet] = true;

        emit WalletCreated(wallet, owner, agentId, agentType);
    }

    /// @inheritdoc ISpraayWalletFactory
    function predictWalletAddress(
        address owner,
        bytes32 salt
    ) external view override returns (address predicted) {
        bytes32 finalSalt = keccak256(abi.encodePacked(owner, salt));
        predicted = _predictCloneAddress(walletImplementation, finalSalt);
    }

    // ──────────────────────────────────────────────
    //  Registry queries
    // ──────────────────────────────────────────────

    /// @inheritdoc ISpraayWalletFactory
    function totalWallets() external view override returns (uint256) {
        return _wallets.length;
    }

    /// @inheritdoc ISpraayWalletFactory
    function walletAt(uint256 index) external view override returns (address) {
        require(index < _wallets.length, "SWF: index out of bounds");
        return _wallets[index];
    }

    /// @inheritdoc ISpraayWalletFactory
    function isSpraayWallet(address addr) external view override returns (bool) {
        return _isWallet[addr];
    }

    /// @notice Get all wallets (paginated)
    /// @param offset Start index
    /// @param limit Max number to return
    function getWallets(uint256 offset, uint256 limit) 
        external view 
        returns (address[] memory wallets) 
    {
        uint256 total = _wallets.length;
        if (offset >= total) return new address[](0);

        uint256 end = offset + limit;
        if (end > total) end = total;

        wallets = new address[](end - offset);
        for (uint256 i = offset; i < end; i++) {
            wallets[i - offset] = _wallets[i];
        }
    }

    // ──────────────────────────────────────────────
    //  Admin functions
    // ──────────────────────────────────────────────

    function setPaused(bool _paused) external onlyAdmin {
        paused = _paused;
        emit Paused(_paused);
    }

    function transferAdmin(address newAdmin) external onlyAdmin {
        require(newAdmin != address(0), "SWF: zero admin");
        address old = admin;
        admin = newAdmin;
        emit AdminChanged(old, newAdmin);
    }

    // ──────────────────────────────────────────────
    //  EIP-1167 Minimal Proxy (Clone)
    // ──────────────────────────────────────────────

    /**
     * @dev Deploys an EIP-1167 minimal proxy using CREATE2.
     *      This is the same pattern used by OpenZeppelin Clones library.
     *      Each clone is only 45 bytes and delegates all calls to the
     *      implementation contract.
     */
    function _deployClone(
        address implementation,
        bytes32 salt
    ) internal returns (address instance) {
        bytes20 targetBytes = bytes20(implementation);
        assembly {
            let clone := mload(0x40)
            mstore(clone, 0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000000000000000000000)
            mstore(add(clone, 0x14), targetBytes)
            mstore(add(clone, 0x28), 0x5af43d82803e903d91602b57fd5bf30000000000000000000000000000000000)
            instance := create2(0, clone, 0x37, salt)
        }
        require(instance != address(0), "SWF: clone deploy failed");
    }

    /**
     * @dev Predict the address of a clone deployed via CREATE2.
     */
    function _predictCloneAddress(
        address implementation,
        bytes32 salt
    ) internal view returns (address predicted) {
        bytes20 targetBytes = bytes20(implementation);
        bytes32 bytecodeHash;
        assembly {
            let clone := mload(0x40)
            mstore(clone, 0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000000000000000000000)
            mstore(add(clone, 0x14), targetBytes)
            mstore(add(clone, 0x28), 0x5af43d82803e903d91602b57fd5bf30000000000000000000000000000000000)
            bytecodeHash := keccak256(clone, 0x37)
        }
        predicted = address(uint160(uint256(keccak256(
            abi.encodePacked(bytes1(0xff), address(this), salt, bytecodeHash)
        ))));
    }
}
