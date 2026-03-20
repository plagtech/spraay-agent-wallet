/**
 * Spraay Agent Wallet SDK
 * 
 * Drop-in SDK for AI agent frameworks to self-provision wallets
 * via the Spraay x402 Gateway.
 * 
 * Usage:
 * 
 *   import { SpraayWallet } from 'spraay-agent-wallet';
 * 
 *   // Create a managed wallet (Spraay generates keys)
 *   const wallet = await SpraayWallet.provision({
 *     agentId: 'my-trading-agent-001',
 *     agentType: 'langchain',
 *     mode: 'managed',
 *   });
 *   console.log(wallet.address); // 0x...
 * 
 *   // Add a session key for autonomous operation
 *   await wallet.addSessionKey({
 *     spendLimitEth: '0.5',
 *     durationHours: 24,
 *     allowedTargets: ['0x...SpraayBatchContract'],
 *   });
 * 
 *   // Execute a transaction via session key
 *   await wallet.execute({
 *     target: '0x...SpraayBatchContract',
 *     value: '0',
 *     data: '0x...',
 *   });
 * 
 * Compatible with: ElizaOS, LangChain, CrewAI, AutoGen, 
 *                  Goose, Google ADK, smolagents
 */

import { ethers } from 'ethers';

// ─────────────────────────────────────────────────────
//  Types
// ─────────────────────────────────────────────────────

export interface ProvisionParams {
  agentId: string;
  agentType: 'eliza' | 'langchain' | 'crewai' | 'autogen' | 'goose' | 'adk' | 'custom';
  mode?: 'managed' | 'self-custody';
  ownerAddress?: string;  // Required for self-custody
}

export interface SessionKeyParams {
  spendLimitEth: string;
  durationHours: number;
  allowedTargets?: string[];
}

export interface WalletInfo {
  walletAddress: string;
  ownerAddress: string;
  agentId: string;
  agentType: string;
  balanceEth: string;
  chainId: number;
  sessionKeys: SessionKeyInfo[];
}

export interface SessionKeyInfo {
  address: string;
  valid: boolean;
  remainingSpend: string;
  expiry: string;
}

export interface ExecuteParams {
  target: string;
  value?: string;
  data?: string;
}

// ─────────────────────────────────────────────────────
//  SDK
// ─────────────────────────────────────────────────────

export class SpraayWallet {
  public readonly address: string;
  public readonly ownerAddress: string;
  public readonly chainId: number;
  
  private gatewayUrl: string;
  private x402PaymentHeader: string;
  private sessionKey?: ethers.Wallet;

  private constructor(
    address: string,
    ownerAddress: string,
    chainId: number,
    gatewayUrl: string,
    x402PaymentHeader: string,
  ) {
    this.address = address;
    this.ownerAddress = ownerAddress;
    this.chainId = chainId;
    this.gatewayUrl = gatewayUrl;
    this.x402PaymentHeader = x402PaymentHeader;
  }

  // ─────────────────────────────────────────────────
  //  Static factory — provision a new wallet
  // ─────────────────────────────────────────────────

  /**
   * Provision a new Spraay Agent Wallet.
   * 
   * This is the entry point. An agent calls this once to get a wallet.
   * After that, it uses session keys for all operations.
   */
  static async provision(
    params: ProvisionParams,
    options: {
      gatewayUrl?: string;
      x402PaymentHeader: string;
    }
  ): Promise<SpraayWallet> {
    const gatewayUrl = options.gatewayUrl || 'https://gateway.spraay.app';
    
    const response = await fetch(`${gatewayUrl}/v1/wallet/provision`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-402-Payment': options.x402PaymentHeader,
      },
      body: JSON.stringify({
        agentId: params.agentId,
        agentType: params.agentType,
        mode: params.mode || 'managed',
        ownerAddress: params.ownerAddress,
      }),
    });

    if (!response.ok) {
      const err = await response.json();
      throw new Error(`Wallet provisioning failed: ${err.error}`);
    }

    const data = await response.json();
    
    return new SpraayWallet(
      data.wallet.walletAddress,
      data.wallet.ownerAddress,
      data.wallet.chainId,
      gatewayUrl,
      options.x402PaymentHeader,
    );
  }

  /**
   * Connect to an existing Spraay Agent Wallet.
   */
  static connect(
    walletAddress: string,
    options: {
      gatewayUrl?: string;
      x402PaymentHeader: string;
    }
  ): SpraayWallet {
    const gatewayUrl = options.gatewayUrl || 'https://gateway.spraay.app';
    
    return new SpraayWallet(
      walletAddress,
      '', // Will be populated on getInfo()
      8453,
      gatewayUrl,
      options.x402PaymentHeader,
    );
  }

  // ─────────────────────────────────────────────────
  //  Session key management
  // ─────────────────────────────────────────────────

  /**
   * Add a session key to this wallet.
   * 
   * Returns a session key wallet that the agent can use
   * to sign transactions within the spending limits.
   */
  async addSessionKey(params: SessionKeyParams): Promise<{
    sessionKeyAddress: string;
    sessionKeySigner: ethers.Wallet;
    expiresAt: string;
  }> {
    // Generate a new session key
    const sessionKeySigner = ethers.Wallet.createRandom();

    const response = await fetch(`${this.gatewayUrl}/v1/wallet/session-key`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-402-Payment': this.x402PaymentHeader,
      },
      body: JSON.stringify({
        walletAddress: this.address,
        sessionKeyAddress: sessionKeySigner.address,
        spendLimitEth: params.spendLimitEth,
        durationHours: params.durationHours,
        allowedTargets: params.allowedTargets || [],
      }),
    });

    if (!response.ok) {
      const err = await response.json();
      throw new Error(`Session key creation failed: ${err.error}`);
    }

    const data = await response.json();
    this.sessionKey = sessionKeySigner;

    return {
      sessionKeyAddress: sessionKeySigner.address,
      sessionKeySigner,
      expiresAt: data.session.expiresAt,
    };
  }

  /**
   * Revoke a session key.
   */
  async revokeSessionKey(sessionKeyAddress: string): Promise<void> {
    const response = await fetch(`${this.gatewayUrl}/v1/wallet/revoke-key`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-402-Payment': this.x402PaymentHeader,
      },
      body: JSON.stringify({
        walletAddress: this.address,
        sessionKeyAddress,
      }),
    });

    if (!response.ok) {
      const err = await response.json();
      throw new Error(`Revoke failed: ${err.error}`);
    }
  }

  // ─────────────────────────────────────────────────
  //  Wallet info
  // ─────────────────────────────────────────────────

  /**
   * Get comprehensive wallet info.
   */
  async getInfo(): Promise<WalletInfo> {
    const response = await fetch(
      `${this.gatewayUrl}/v1/wallet/info/${this.address}`,
      {
        headers: { 'X-402-Payment': this.x402PaymentHeader },
      }
    );

    if (!response.ok) {
      const err = await response.json();
      throw new Error(`Get info failed: ${err.error}`);
    }

    const data = await response.json();
    return data.wallet;
  }

  // ─────────────────────────────────────────────────
  //  Convenience: Integration examples
  // ─────────────────────────────────────────────────

  /**
   * Example: ElizaOS plugin integration
   * 
   * const spraayWalletPlugin = {
   *   name: 'spraay-wallet',
   *   actions: [{
   *     name: 'GET_WALLET',
   *     handler: async (runtime) => {
   *       const wallet = await SpraayWallet.provision({
   *         agentId: runtime.agentId,
   *         agentType: 'eliza',
   *       }, { x402PaymentHeader: runtime.getX402Header() });
   *       return wallet.address;
   *     }
   *   }]
   * };
   */

  /**
   * Example: LangChain tool integration
   * 
   * import { tool } from '@langchain/core/tools';
   * 
   * const spraayWalletTool = tool(async ({ agentId }) => {
   *   const wallet = await SpraayWallet.provision({
   *     agentId,
   *     agentType: 'langchain',
   *   }, { x402PaymentHeader: process.env.X402_HEADER });
   *   return `Wallet created: ${wallet.address}`;
   * }, {
   *   name: 'create_spraay_wallet',
   *   description: 'Create a new smart contract wallet for this agent',
   *   schema: z.object({ agentId: z.string() }),
   * });
   */
}

export default SpraayWallet;
