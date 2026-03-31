# Contributing to Spraay Agent Wallet

Thank you for your interest in contributing to Spraay Agent Wallet! This document provides guidelines and instructions for contributing to this smart contract wallet system designed for AI agents on Base.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Environment](#development-environment)
- [Project Structure](#project-structure)
- [Coding Standards](#coding-standards)
- [Testing Guidelines](#testing-guidelines)
- [Security Considerations](#security-considerations)
- [Submitting Changes](#submitting-changes)
- [Contribution Areas](#contribution-areas)

## Code of Conduct

This project adheres to a standard of professionalism and respect. We expect all contributors to:
- Be respectful and constructive in all interactions
- Focus on what's best for AI agent wallet security and usability
- Accept constructive criticism gracefully
- Prioritize security in all code changes

## Getting Started

### Prerequisites

- **Node.js** (v18 or higher)
- **npm** or **pnpm**
- **Git**
- **Solidity** knowledge (v0.8.24)
- **Hardhat** familiarity
- Understanding of **ERC-4337** account abstraction

### Quick Start

1. **Fork and clone the repository:**
   ```bash
   git clone https://github.com/YOUR_USERNAME/spraay-agent-wallet.git
   cd spraay-agent-wallet
   ```

2. **Install dependencies:**
   ```bash
   npm install
   ```

3. **Set up environment variables:**
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

4. **Compile contracts:**
   ```bash
   npm run compile
   ```

5. **Run tests:**
   ```bash
   npm run test
   ```

## Development Environment

### Required Environment Variables

Create a `.env` file with:

```env
# Required for deployment
PRIVATE_KEY=your_private_key_here
BASE_RPC_URL=https://mainnet.base.org
BASESCAN_API_KEY=your_basescan_api_key

# Optional: For Supabase integration
SUPABASE_URL=your_supabase_url
SUPABASE_KEY=your_supabase_key
```

**Security Note:** Never commit your `.env` file or private keys to version control.

### Network Configuration

The project supports two networks:

| Network | Chain ID | Purpose |
|---------|----------|---------|
| Base Sepolia | 84532 | Testing and development |
| Base Mainnet | 8453 | Production deployments |

## Project Structure

```
spraay-agent-wallet/
├── contracts/
│   ├── SpraayAgentWallet.sol      # Core wallet implementation
│   ├── SpraayWalletFactory.sol    # Factory for wallet deployment
│   └── interfaces/
│       ├── ISpraayAgentWallet.sol
│       └── ISpraayWalletFactory.sol
├── scripts/
│   ├── deploy.ts                  # Deployment scripts
│   ├── sdk.ts                     # SDK utilities
│   └── wallet-service.ts          # Wallet provisioning service
├── test/                          # Test files (create this directory)
├── hardhat.config.ts              # Hardhat configuration
└── package.json
```

### Core Components

#### SpraayAgentWallet
The main smart contract wallet featuring:
- **Session Keys**: Time-bounded, spending-limited keys for autonomous operation
- **Batch Execution**: Multi-call transactions for gas efficiency
- **Agent Metadata**: Identity and ProofLayer integration
- **ERC-4337 Compatibility**: Account abstraction support

#### SpraayWalletFactory
Factory contract for CREATE2 deterministic wallet deployment:
- Deploys minimal proxy wallets (EIP-1167)
- Ensures predictable addresses
- Manages initialization

## Coding Standards

### Solidity Style Guide

We follow the [Solidity Style Guide](https://docs.soliditylang.org/en/latest/style-guide.html) with these additions:

1. **Version**: Use `pragma solidity ^0.8.24;`
2. **License**: All files must include `// SPDX-License-Identifier: GPL-3.0`
3. **NatSpec**: Document all public/external functions:
   ```solidity
   /**
    * @notice Brief description of what the function does
    * @param paramName Description of the parameter
    * @return Description of the return value
    */
   ```

4. **Naming Conventions**:
   - `PascalCase` for contracts and interfaces
   - `camelCase` for functions and variables
   - `SCREAMING_SNAKE_CASE` for constants
   - `_leadingUnderscore` for private/internal functions

5. **Event Naming**: Use past tense (e.g., `WalletCreated`, `SessionKeyAdded`)

### Code Organization

```solidity
// 1. SPDX and pragma
// 2. Imports
// 3. NatSpec documentation
// 4. Contract declaration
// 5. Events
// 6. Errors
// 7. State variables
// 8. Modifiers
// 9. Constructor
// 10. External functions
// 11. Public functions
// 12. Internal functions
// 13. Private functions
```

### TypeScript Standards

- Use strict TypeScript configuration
- Prefer `const` over `let`
- Use async/await for asynchronous operations
- Document function parameters and return types

## Testing Guidelines

### Running Tests

```bash
# Run all tests
npm run test

# Run with gas reporting
npx hardhat test --gas

# Run specific test file
npx hardhat test test/SpraayAgentWallet.test.ts
```

### Test Requirements

1. **Unit Tests**: Test each function in isolation
2. **Integration Tests**: Test contract interactions
3. **Security Tests**: Test access controls and edge cases

### Test Structure

```typescript
describe("SpraayAgentWallet", () => {
  beforeEach(async () => {
    // Deploy fresh contracts
  });

  describe("Session Keys", () => {
    it("should add a session key with spending limit", async () => {
      // Test implementation
    });

    it("should reject expired session keys", async () => {
      // Test implementation
    });
  });
});
```

### Test Coverage Goals

- Minimum 80% line coverage
- 100% coverage for critical security functions
- All access control paths tested

## Security Considerations

This is a financial smart contract system. Security is paramount:

### Critical Security Checks

1. **Access Control**: Verify all `onlyOwner` and permission checks
2. **Reentrancy**: Use checks-effects-interactions pattern
3. **Integer Overflow**: Solidity 0.8.x handles this, but be mindful of casting
4. **Front-running**: Consider transaction ordering in design
5. **Session Key Limits**: Ensure spending limits are strictly enforced

### Security Checklist for PRs

- [ ] No hardcoded private keys or sensitive data
- [ ] All external calls validated
- [ ] Reentrancy guards where needed
- [ ] Proper error handling with custom errors
- [ ] Events emitted for state changes
- [ ] Gas optimizations considered

### Audit Preparation

Before major releases:
1. Run Slither static analysis
2. Run Mythril symbolic execution
3. Review with Echidna fuzzing (if applicable)
4. Document all known limitations

## Submitting Changes

### Pull Request Process

1. **Create a branch:**
   ```bash
   git checkout -b feature/your-feature-name
   ```

2. **Make your changes:**
   - Follow coding standards
   - Add tests for new functionality
   - Update documentation

3. **Test thoroughly:**
   ```bash
   npm run compile
   npm run test
   ```

4. **Commit with clear messages:**
   ```bash
   git commit -m "feat: add batch transaction support for session keys"
   ```

5. **Push and create PR:**
   ```bash
   git push origin feature/your-feature-name
   ```

### PR Requirements

- Clear description of changes
- Link to any related issues
- Test results included
- Documentation updated
- No merge conflicts

### Commit Message Format

We follow [Conventional Commits](https://www.conventionalcommits.org/):

- `feat:` New feature
- `fix:` Bug fix
- `docs:` Documentation changes
- `test:` Test additions/changes
- `refactor:` Code refactoring
- `security:` Security improvements
- `perf:` Performance improvements

## Contribution Areas

### High Priority

1. **Test Suite**: Comprehensive test coverage is needed
2. **Documentation**: Expand inline documentation and examples
3. **Security Audit**: Formal security review
4. **Gas Optimization**: Optimize hot paths

### Medium Priority

1. **SDK Improvements**: Enhance TypeScript SDK
2. **Session Key Management**: Better key rotation and revocation
3. **Multi-call Optimization**: More efficient batching strategies
4. **ProofLayer Integration**: Enhanced agent reputation scoring

### Low Priority

1. **Developer Tooling**: Better debugging tools
2. **Analytics**: On-chain metrics and monitoring
3. **Alternative Networks**: Support for other L2s
4. **Frontend Examples**: Demo applications

### Good First Issues

- Add NatSpec documentation to existing functions
- Write unit tests for session key management
- Create example scripts for common operations
- Improve error messages

## Questions?

- Open an issue for bugs or feature requests
- Join the Spraay community discussions
- Review existing PRs for code style examples

## License

By contributing, you agree that your contributions will be licensed under the GPL-3.0 License.

---

**Thank you for helping make AI agent wallets safer and more accessible!** 🚀