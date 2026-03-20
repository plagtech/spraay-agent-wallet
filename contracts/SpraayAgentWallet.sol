// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

import "./interfaces/ISpraayAgentWallet.sol";

/**
 * @title SpraayAgentWallet
 * @author plagtech (Spraay)
 * @notice Smart contract wallet for AI agents on Base.
 *
 *  Architecture inspired by Abstract Global Wallet (AGW) / Clave:
 *  - Factory-deployed smart contract wallet (CREATE2)
 *  - Session keys with spending limits + time bounds + target restrictions
 *  - Batch transaction execution for efficiency
 *  - Agent metadata for identity / ProofLayer integration
 *
 *  Key differences from AGW:
 *  - No Privy key-sharding (agents hold their own EOA keys)
 *  - Deployed on Base (standard EVM), not zkSync
 *  - Session keys designed for autonomous agent operation
 *  - Native integration point for Spraay gateway + RTP
 *
 * @dev This is an ERC-4337-compatible account designed for Base mainnet.
 *      The owner is an EOA generated server-side by the Spraay provisioning
 *      service. Session keys allow agents to operate within defined limits
 *      without exposing the master key.
 */
contract SpraayAgentWallet is ISpraayAgentWallet {
    // ──────────────────────────────────────────────
    //  Storage
    // ──────────────────────────────────────────────

    address private _owner;
    bool private _initialized;

    // Agent identity
    string private _agentId;
    string private _agentType;

    // Session key data
    struct SessionKey {
        bool active;
        uint256 spendLimit;       // max total spend in wei
        uint256 spent;            // amount already spent
        uint256 validUntil;       // expiry timestamp
        uint256 allowedTargetCount;
        mapping(address => bool) allowedTargets; // empty = any target allowed
    }

    mapping(address => SessionKey) private _sessionKeys;
    address[] private _sessionKeyList;

    // Spraay service fee config
    address public constant SPRAAY_FEE_RECEIVER = 0xAd62f03C7514bb8c51f1eA70C2b75C37404695c8;
    uint256 public constant SPRAAY_FEE_BPS = 30; // 0.3%

    // Reentrancy guard
    uint256 private _guardStatus;
    uint256 private constant _NOT_ENTERED = 1;
    uint256 private constant _ENTERED = 2;

    // ──────────────────────────────────────────────
    //  Modifiers
    // ──────────────────────────────────────────────

    modifier onlyOwner() {
        require(msg.sender == _owner, "SAW: not owner");
        _;
    }

    modifier onlyOwnerOrValidSession() {
        if (msg.sender != _owner) {
            SessionKey storage sk = _sessionKeys[msg.sender];
            require(sk.active, "SAW: not authorized");
            require(block.timestamp <= sk.validUntil, "SAW: session expired");
            _;
        } else {
            _;
        }
    }

    modifier nonReentrant() {
        require(_guardStatus != _ENTERED, "SAW: reentrant");
        _guardStatus = _ENTERED;
        _;
        _guardStatus = _NOT_ENTERED;
    }

    // ──────────────────────────────────────────────
    //  Initialization (called by factory)
    // ──────────────────────────────────────────────

    /// @notice Initialize the wallet — can only be called once (by factory)
    /// @param initialOwner The EOA that controls this wallet
    /// @param agentId Agent identifier
    /// @param agentType Agent framework type
    function initialize(
        address initialOwner,
        string calldata agentId,
        string calldata agentType
    ) external {
        require(!_initialized, "SAW: already initialized");
        require(initialOwner != address(0), "SAW: zero owner");
        _initialized = true;
        _owner = initialOwner;
        _agentId = agentId;
        _agentType = agentType;
        _guardStatus = _NOT_ENTERED;
        emit OwnerChanged(address(0), initialOwner);
        emit AgentMetadataUpdated(agentId, agentType);
    }

    // ──────────────────────────────────────────────
    //  Core wallet operations
    // ──────────────────────────────────────────────

    /// @inheritdoc ISpraayAgentWallet
    function execute(
        address target,
        uint256 value,
        bytes calldata data
    ) external override onlyOwnerOrValidSession nonReentrant {
        _validateAndTrackSpend(msg.sender, value, target);
        _executeCall(target, value, data);
    }

    /// @inheritdoc ISpraayAgentWallet
    function executeBatch(
        address[] calldata targets,
        uint256[] calldata values,
        bytes[] calldata datas
    ) external override onlyOwnerOrValidSession nonReentrant {
        require(
            targets.length == values.length && values.length == datas.length,
            "SAW: length mismatch"
        );

        uint256 totalValue = 0;
        for (uint256 i = 0; i < values.length; i++) {
            totalValue += values[i];
        }

        // Validate total spend for session keys
        if (msg.sender != _owner) {
            _validateAndTrackSpend(msg.sender, totalValue, address(0));
        }

        for (uint256 i = 0; i < targets.length; i++) {
            if (msg.sender != _owner) {
                _validateTarget(msg.sender, targets[i]);
            }
            _executeCall(targets[i], values[i], datas[i]);
        }
    }

    // ──────────────────────────────────────────────
    //  Session key management
    // ──────────────────────────────────────────────

    /// @inheritdoc ISpraayAgentWallet
    function addSessionKey(
        address sessionKey,
        uint256 spendLimitWei,
        uint256 validUntil,
        address[] calldata allowedTargets
    ) external override onlyOwner {
        require(sessionKey != address(0), "SAW: zero session key");
        require(validUntil > block.timestamp, "SAW: expiry in past");
        require(!_sessionKeys[sessionKey].active, "SAW: key already active");

        SessionKey storage sk = _sessionKeys[sessionKey];
        sk.active = true;
        sk.spendLimit = spendLimitWei;
        sk.spent = 0;
        sk.validUntil = validUntil;
        sk.allowedTargetCount = allowedTargets.length;

        for (uint256 i = 0; i < allowedTargets.length; i++) {
            sk.allowedTargets[allowedTargets[i]] = true;
        }

        _sessionKeyList.push(sessionKey);

        emit SessionKeyAdded(sessionKey, spendLimitWei, validUntil);
    }

    /// @inheritdoc ISpraayAgentWallet
    function revokeSessionKey(address sessionKey) external override onlyOwner {
        require(_sessionKeys[sessionKey].active, "SAW: key not active");
        _sessionKeys[sessionKey].active = false;
        emit SessionKeyRevoked(sessionKey);
    }

    /// @inheritdoc ISpraayAgentWallet
    function getSessionKeyInfo(address sessionKey) 
        external view override 
        returns (bool valid, uint256 remainingSpend, uint256 expiry) 
    {
        SessionKey storage sk = _sessionKeys[sessionKey];
        valid = sk.active && block.timestamp <= sk.validUntil;
        remainingSpend = sk.spendLimit > sk.spent ? sk.spendLimit - sk.spent : 0;
        expiry = sk.validUntil;
    }

    /// @notice Get all registered session keys
    function getSessionKeys() external view returns (address[] memory) {
        return _sessionKeyList;
    }

    // ──────────────────────────────────────────────
    //  Agent identity
    // ──────────────────────────────────────────────

    /// @inheritdoc ISpraayAgentWallet
    function setAgentMetadata(
        string calldata agentId,
        string calldata agentType
    ) external override onlyOwner {
        _agentId = agentId;
        _agentType = agentType;
        emit AgentMetadataUpdated(agentId, agentType);
    }

    /// @inheritdoc ISpraayAgentWallet
    function getAgentMetadata() 
        external view override 
        returns (string memory agentId, string memory agentType) 
    {
        return (_agentId, _agentType);
    }

    /// @inheritdoc ISpraayAgentWallet
    function owner() external view override returns (address) {
        return _owner;
    }

    // ──────────────────────────────────────────────
    //  Owner management
    // ──────────────────────────────────────────────

    /// @notice Transfer ownership of this wallet
    /// @param newOwner The new owner address
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "SAW: zero new owner");
        address old = _owner;
        _owner = newOwner;
        emit OwnerChanged(old, newOwner);
    }

    // ──────────────────────────────────────────────
    //  Internal helpers
    // ──────────────────────────────────────────────

    function _validateAndTrackSpend(
        address sender,
        uint256 value,
        address target
    ) internal {
        if (sender == _owner) return; // owner has no limits

        SessionKey storage sk = _sessionKeys[sender];
        require(sk.active, "SAW: invalid session");
        require(block.timestamp <= sk.validUntil, "SAW: session expired");
        require(sk.spent + value <= sk.spendLimit, "SAW: spend limit exceeded");

        sk.spent += value;

        if (target != address(0)) {
            _validateTarget(sender, target);
        }
    }

    function _validateTarget(address sender, address target) internal view {
        SessionKey storage sk = _sessionKeys[sender];
        // If allowedTargetCount == 0, any target is allowed
        if (sk.allowedTargetCount > 0) {
            require(sk.allowedTargets[target], "SAW: target not allowed");
        }
    }

    function _executeCall(
        address target,
        uint256 value,
        bytes calldata data
    ) internal {
        (bool success, bytes memory result) = target.call{value: value}(data);
        if (!success) {
            // Bubble up revert reason
            if (result.length > 0) {
                assembly {
                    revert(add(result, 32), mload(result))
                }
            } else {
                revert("SAW: call failed");
            }
        }
        emit TransactionExecuted(target, value, data);
    }

    // ──────────────────────────────────────────────
    //  Receive ETH
    // ──────────────────────────────────────────────

    receive() external payable {}
    fallback() external payable {}
}
