// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

/**
 * @title ISpraayAgentWallet
 * @notice Interface for Spraay Agent Wallets — smart contract wallets
 *         designed for AI agents to operate autonomously on Base.
 * @dev    Inspired by Abstract Global Wallet (AGW) architecture, adapted
 *         from Clave/zkSync native AA for standard EVM (ERC-4337 compatible).
 *         Key difference: no Privy key-sharding — agents hold their own keys
 *         and operate via session keys with spending limits.
 */
interface ISpraayAgentWallet {
    // ──────────────────────────────────────────────
    //  Events
    // ──────────────────────────────────────────────
    event SessionKeyAdded(address indexed sessionKey, uint256 spendLimit, uint256 expiry);
    event SessionKeyRevoked(address indexed sessionKey);
    event TransactionExecuted(address indexed target, uint256 value, bytes data);
    event OwnerChanged(address indexed oldOwner, address indexed newOwner);
    event AgentMetadataUpdated(string agentId, string agentType);

    // ──────────────────────────────────────────────
    //  Core wallet operations
    // ──────────────────────────────────────────────

    /// @notice Execute a transaction from this wallet
    /// @param target The contract or address to call
    /// @param value ETH value to send
    /// @param data Calldata for the transaction
    function execute(address target, uint256 value, bytes calldata data) external;

    /// @notice Execute a batch of transactions atomically
    /// @param targets Array of target addresses
    /// @param values Array of ETH values
    /// @param datas Array of calldata
    function executeBatch(
        address[] calldata targets,
        uint256[] calldata values,
        bytes[] calldata datas
    ) external;

    // ──────────────────────────────────────────────
    //  Session key management
    // ──────────────────────────────────────────────

    /// @notice Add a session key with spending limits and time bounds
    /// @param sessionKey The address that can sign transactions
    /// @param spendLimitWei Maximum total spend in wei for this session
    /// @param validUntil Unix timestamp when session expires
    /// @param allowedTargets Contracts this session key can interact with (empty = any)
    function addSessionKey(
        address sessionKey,
        uint256 spendLimitWei,
        uint256 validUntil,
        address[] calldata allowedTargets
    ) external;

    /// @notice Revoke a session key immediately
    /// @param sessionKey The session key to revoke
    function revokeSessionKey(address sessionKey) external;

    /// @notice Check if a session key is valid
    /// @param sessionKey The session key to check
    /// @return valid Whether the key is currently valid
    /// @return remainingSpend Remaining spend allowance in wei
    /// @return expiry When the session expires
    function getSessionKeyInfo(address sessionKey) 
        external view returns (bool valid, uint256 remainingSpend, uint256 expiry);

    // ──────────────────────────────────────────────
    //  Agent identity
    // ──────────────────────────────────────────────

    /// @notice Set metadata identifying this agent
    /// @param agentId Unique identifier for the agent (e.g., email, UUID)
    /// @param agentType Type of agent (e.g., "eliza", "crewai", "langchain", "custom")
    function setAgentMetadata(string calldata agentId, string calldata agentType) external;

    /// @notice Get the agent metadata
    function getAgentMetadata() external view returns (string memory agentId, string memory agentType);

    /// @notice Get the wallet owner
    function owner() external view returns (address);
}
