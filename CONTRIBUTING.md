# Contributing to Spraay Agent Wallet

Thank you for your interest in contributing to Spraay Agent Wallet! This document provides guidelines and instructions for contributing to our smart contract wallet system for AI agents on Base.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Setup](#development-setup)
- [Project Structure](#project-structure)
- [Smart Contract Development](#smart-contract-development)
- [Testing](#testing)
- [Deployment](#deployment)
- [Submitting Changes](#submitting-changes)
- [Security](#security)
- [Areas for Contribution](#areas-for-contribution)

## Code of Conduct

This project and everyone participating in it is governed by our commitment to:

- **Security First**: All contributions must prioritize the safety of agent funds
- **Respectful Communication**: Be kind, constructive, and professional
- **Collaborative Spirit**: Help others learn and grow
- **Transparency**: Document decisions and trade-offs clearly

## Getting Started

### Prerequisites

Before contributing, ensure you have:

- **Node.js 18+** (LTS recommended)
- **npm** or **yarn**
- **Git**
- **A Base-compatible wallet** (MetaMask, Rainbow, Coinbase Wallet)
- **Test ETH** on Base Sepolia (from [Base Faucet](https://www.coinbase.com/faucets/base-sepolia-faucet))

### Quick Start

1. **Fork the repository** on GitHub
2. **Clone your fork**:
   ```bash
   git clone https://github.com/YOUR_USERNAME/spraay-agent-wallet.git
   cd spraay-agent-wallet
   ```

3. **Install dependencies**:
   ```bash
   npm install
   ```

4. **Set up environment variables**:
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

## Development Setup

### Environment Configuration

Create a `.env` file with the following variables:

```env
# Required for deployment
PRIVATE_KEY=your_private_key_here
BASE_RPC_URL=https://mainnet.base.org
BASESCAN_API_KEY=your_basescan_api_key

# Optional: Supabase integration
SUPABASE_URL=your_supabase_url
SUPABASE_KEY=your_supabase_key
```

**Never commit your `.env` file or private keys to the repository.**

### Compile Contracts

```bash
npm run compile
```

### Run Tests

```bash
npm test
```

## Project Structure

```
spraay-agent-wallet/
├── contracts/              # Smart contract source files
│   ├── interfaces/        # Contract interfaces
│   ├── SpraayAgentWallet.sol      # Core wallet implementation
│   └── SpraayWalletFactory.sol    # Factory for deploying wallets
├── scripts/               # Deployment and utility scripts
│   └── deploy.ts         # Main deployment script
├── test/                  # Test files (if any)
├── hardhat.config.ts     # Hardhat configuration
├── package.json          # Node.js dependencies
└── README.md             # Project documentation
```

## Smart Contract Development

### Architecture Overview

Spraay Agent Wallet consists of two core contracts:

1. **SpraayWalletFactory** — Deploys new agent wallets using CREATE2 (EIP-1167 minimal proxies)
2. **SpraayAgentWallet** — Core wallet implementation with:
   - Session key management (spending limits, time bounds, target restrictions)
   - Batch transaction execution
   - Agent metadata (agentId, agentType for ProofLayer integration)
   - ERC-4337 compatibility

### Solidity Standards

- **Version**: `^0.8.24`
- **License**: GPL-3.0
- **Optimizer**: Enabled with 200 runs
- **Style**: Follow the existing code style in each file

### Key Patterns

1. **Factory Pattern**: Wallets are deployed as minimal proxies (EIP-1167) for gas efficiency
2. **Session Keys**: Allow agents to operate within defined limits without exposing the master key
3. **Access Control**: Only owner can add/remove session keys; session keys have restricted permissions
4. **Batch Execution**: Multiple calls in a single transaction for gas efficiency

### Adding New Features

When modifying contracts:

1. **Update interfaces** in `contracts/interfaces/` if adding public functions
2. **Follow existing patterns** for access control and error handling
3. **Consider gas costs** — agents operate autonomously and pay their own gas
4. **Test thoroughly** — Use Hardhat's local network and Base Sepolia

Example session key addition:
```solidity
function addSessionKey(
    address sessionKey,
    uint256 spendLimit,
    uint256 validUntil,
    address[] calldata allowedTargets
) external onlyOwner {
    // Implementation follows existing pattern in SpraayAgentWallet.sol
}
```

## Testing

### Local Testing

```bash
# Start local Hardhat network
npx hardhat node

# In another terminal, run tests
npx hardhat test --network localhost
```

### Testnet Testing

1. Get Base Sepolia ETH from the [faucet](https://www.coinbase.com/faucets/base-sepolia-faucet)
2. Deploy to testnet:
   ```bash
   npm run deploy:base-testnet
   ```
3. Verify contracts on Basescan:
   ```bash
   npx hardhat verify --network base-sepolia DEPLOYED_CONTRACT_ADDRESS
   ```

### Test Coverage

Aim for comprehensive test coverage:
- Session key lifecycle (add, use, remove)
- Spending limit enforcement
- Time-bound restrictions
- Target restrictions
- Batch execution
- Owner-only functions
- Edge cases (zero values, expired keys, etc.)

## Deployment

### Testnet (Base Sepolia)

```bash
npm run deploy:base-testnet
```

### Mainnet (Base)

**⚠️ Warning**: Mainnet deployment requires careful consideration and should only be done by maintainers.

```bash
npm run deploy:base-mainnet
```

### Verification

After deployment, verify contracts on Basescan:

```bash
npx hardhat verify --network base CONTRACT_ADDRESS [constructor_args]
```

## Submitting Changes

### Pull Request Process

1. **Create a branch**:
   ```bash
   git checkout -b feature/your-feature-name
   ```

2. **Make your changes** following our guidelines

3. **Test thoroughly** — Run all tests and manual testing on testnet

4. **Commit with clear messages**:
   ```bash
   git commit -m "feat: add batch execution gas optimization
   
   - Reduces gas cost by 15% for multi-call transactions
   - Adds test coverage for edge cases
   - Updates documentation"
   ```

5. **Push to your fork**:
   ```bash
   git push origin feature/your-feature-name
   ```

6. **Open a Pull Request**:
   - Use a clear title describing the change
   - Reference any related issues
   - Include test results
   - Request review from maintainers

### Commit Message Convention

We follow conventional commits:

- `feat:` — New feature
- `fix:` — Bug fix
- `docs:` — Documentation changes
- `style:` — Code style changes (formatting, no logic change)
- `refactor:` — Code refactoring
- `test:` — Adding or updating tests
- `chore:` — Maintenance tasks

### PR Review Process

- All PRs require at least one review from a maintainer
- Security-related changes require additional scrutiny
- Address review comments promptly and respectfully
- Squash commits if requested

## Security

### Reporting Vulnerabilities

**Do NOT open public issues for security vulnerabilities.**

Instead:
1. Email security concerns to the maintainers directly
2. Allow time for assessment and fix
3. Coordinate disclosure timeline

### Security Best Practices

When contributing:

- **Never commit private keys** — Use environment variables
- **Use checks-effects-interactions pattern** for external calls
- **Validate all inputs** — Check addresses are not zero, values are within bounds
- **Consider reentrancy** — Use reentrancy guards where appropriate
- **Test edge cases** — Zero values, max values, expired timestamps
- **Document assumptions** — Make security invariants explicit in comments

### Key Security Considerations

1. **Session Key Limits**: Always enforce spending limits and time bounds
2. **Owner Privileges**: Owner has full control; protect the owner key
3. **Batch Execution**: Ensure atomicity — all calls succeed or all revert
4. **Target Restrictions**: Validate allowed targets before execution
5. **Gas Limits**: Consider gas costs for batch operations

## Areas for Contribution

### High Priority

- **Security enhancements** — Additional guards, invariant checks
- **Gas optimizations** — Reduce costs for agent operations
- **Test coverage** — Comprehensive test suite
- **Documentation** — Code comments, architecture diagrams

### Medium Priority

- **New session key features** — Time-based restrictions, operation type limits
- **Integration examples** — ElizaOS, LangChain, CrewAI connectors
- **Monitoring tools** — Event indexing, analytics
- **Multi-chain support** — Other L2s beyond Base

### Good First Issues

- Fix typos in documentation
- Add inline code comments
- Improve error messages
- Add event emissions for off-chain tracking
- Write additional test cases

## Integration Guide

### For AI Agent Developers

To integrate Spraay Agent Wallet into your agent:

1. **Provision a wallet** via the Spraay Gateway:
   ```typescript
   const response = await fetch('https://gateway.spraay.app/v1/wallet/provision', {
     method: 'POST',
     headers: { 'Content-Type': 'application/json' },
     body: JSON.stringify({
       agentId: 'your-agent-id',
       agentType: 'trading-bot',
       x402Payment: paymentToken
     })
   });
   const { walletAddress, sessionKey } = await response.json();
   ```

2. **Use session keys** for autonomous operations within defined limits

3. **Monitor transactions** via Basescan or the Spraay dashboard

### For Protocol Developers

To integrate with Spraay Agent Wallet:

1. **Support ERC-4337** — Wallets are compatible with account abstraction
2. **Handle batch calls** — Agents may send multiple operations in one transaction
3. **Respect session limits** — Check if a wallet has active session keys

## Resources

- [Abstract Global Wallet](https://github.com/Abstract-Foundation/agw-contracts) — Inspiration for our architecture
- [ERC-4337 Specification](https://eips.ethereum.org/EIPS/eip-4337) — Account abstraction standard
- [EIP-1167](https://eips.ethereum.org/EIPS/eip-1167) — Minimal proxy standard
- [Base Documentation](https://docs.base.org/) — Base L2 documentation
- [Hardhat Documentation](https://hardhat.org/docs) — Development environment

## Community

### Getting Help

- **GitHub Discussions**: For questions and ideas
- **GitHub Issues**: For bugs and feature requests
- **Spraay Discord**: [discord.gg/spraay](https://discord.gg/spraay) (if available)

### Recognition

Contributors will be:
- Listed in the project README
- Mentioned in release notes
- Invited to contributor channels

## License

By contributing to Spraay Agent Wallet, you agree that your contributions will be licensed under the GPL-3.0 License.

---

Thank you for helping make AI agent wallets safer and more accessible! 🚀
