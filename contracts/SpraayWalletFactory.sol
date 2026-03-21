// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import "./SpraayAgentWallet.sol";
import "./interfaces/ISpraayWalletFactory.sol";

contract SpraayWalletFactory is ISpraayWalletFactory {
    address public walletImplementation;
    address[] private _wallets;
    mapping(address => bool) private _isWallet;
    address public admin;
    bool public paused;

    event AdminChanged(address indexed oldAdmin, address indexed newAdmin);
    event Paused(bool isPaused);

    modifier onlyAdmin() {
        require(msg.sender == admin, "SWF: not admin");
        _;
    }

    modifier whenNotPaused() {
        require(!paused, "SWF: paused");
        _;
    }

    constructor(address _implementation) {
        require(_implementation != address(0), "SWF: zero impl");
        admin = msg.sender;
        walletImplementation = _implementation;
    }

    function createWallet(
        address owner,
        string calldata agentId,
        string calldata agentType,
        bytes32 salt
    ) external override whenNotPaused returns (address wallet) {
        require(owner != address(0), "SWF: zero owner");
        bytes32 finalSalt = keccak256(abi.encodePacked(owner, salt));
        wallet = _deployClone(walletImplementation, finalSalt);
        SpraayAgentWallet(payable(wallet)).initialize(owner, agentId, agentType);
        _wallets.push(wallet);
        _isWallet[wallet] = true;
        emit WalletCreated(wallet, owner, agentId, agentType);
    }

    function predictWalletAddress(
        address owner,
        bytes32 salt
    ) external view override returns (address predicted) {
        bytes32 finalSalt = keccak256(abi.encodePacked(owner, salt));
        predicted = _predictCloneAddress(walletImplementation, finalSalt);
    }

    function totalWallets() external view override returns (uint256) {
        return _wallets.length;
    }

    function walletAt(uint256 index) external view override returns (address) {
        require(index < _wallets.length, "SWF: index out of bounds");
        return _wallets[index];
    }

    function isSpraayWallet(address addr) external view override returns (bool) {
        return _isWallet[addr];
    }

    function getWallets(uint256 offset, uint256 limit) external view returns (address[] memory wallets) {
        uint256 total = _wallets.length;
        if (offset >= total) return new address[](0);
        uint256 end = offset + limit;
        if (end > total) end = total;
        wallets = new address[](end - offset);
        for (uint256 i = offset; i < end; i++) {
            wallets[i - offset] = _wallets[i];
        }
    }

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

    function _deployClone(address implementation, bytes32 salt) internal returns (address instance) {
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

    function _predictCloneAddress(address implementation, bytes32 salt) internal view returns (address predicted) {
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