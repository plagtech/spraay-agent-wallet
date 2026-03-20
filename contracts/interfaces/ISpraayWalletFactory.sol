// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.24;

/**
 * @title ISpraayWalletFactory
 * @notice Factory for deploying Spraay Agent Wallets.
 *         Mirrors the AGW factory pattern: a single factory deploys
 *         deterministic smart contract wallets using CREATE2.
 */
interface ISpraayWalletFactory {
    event WalletCreated(
        address indexed wallet,
        address indexed owner,
        string agentId,
        string agentType
    );

    /// @notice Deploy a new agent wallet
    /// @param owner The EOA that will control this wallet
    /// @param agentId Identifier for the agent
    /// @param agentType Framework type (e.g., "eliza", "langchain")
    /// @param salt Unique salt for CREATE2 deterministic deployment
    /// @return wallet The deployed wallet address
    function createWallet(
        address owner,
        string calldata agentId,
        string calldata agentType,
        bytes32 salt
    ) external returns (address wallet);

    /// @notice Predict the wallet address before deployment
    /// @param owner The owner address
    /// @param salt The deployment salt
    /// @return predicted The predicted wallet address
    function predictWalletAddress(
        address owner,
        bytes32 salt
    ) external view returns (address predicted);

    /// @notice Get the number of wallets deployed
    function totalWallets() external view returns (uint256);

    /// @notice Get wallet address by index
    function walletAt(uint256 index) external view returns (address);

    /// @notice Check if an address is a Spraay Agent Wallet
    function isSpraayWallet(address addr) external view returns (bool);
}
