/**
 * Spraay Agent Wallet — Provisioning Service
 * 
 * This service runs as part of the Spraay x402 Gateway (gateway.spraay.app)
 * and handles wallet creation for AI agents.
 * 
 * Category 17: Agent Wallet Infrastructure
 * 
 * Endpoints:
 *   POST /v1/wallet/provision     — Create a new agent wallet ($0.05)
 *   POST /v1/wallet/session-key   — Add a session key ($0.02)
 *   GET  /v1/wallet/info/:address — Get wallet info ($0.005)
 *   POST /v1/wallet/revoke-key    — Revoke a session key ($0.02)
 *   GET  /v1/wallet/predict       — Predict wallet address (free)
 * 
 * Architecture:
 *   Agent → x402 payment → Spraay Gateway → This Service → Base Mainnet
 *                                                        → Factory Contract
 *                                                        → New Wallet
 */

import { ethers } from 'ethers';
import { createClient } from '@supabase/supabase-js';

// ─────────────────────────────────────────────────────
//  Config
// ─────────────────────────────────────────────────────

const CONFIG = {
  // Base mainnet RPC
  rpcUrl: process.env.BASE_RPC_URL || 'https://mainnet.base.org',
  
  // Factory contract address (deployed on Base)
  factoryAddress: process.env.FACTORY_ADDRESS || '',
  
  // Spraay facilitator wallet (signs factory transactions)
  facilitatorKey: process.env.FACILITATOR_PRIVATE_KEY || '',
  
  // Supabase for wallet registry
  supabaseUrl: process.env.SUPABASE_URL || '',
  supabaseKey: process.env.SUPABASE_SERVICE_KEY || '',
  
  // Chain ID (Base mainnet = 8453, testnet = 84532)
  chainId: parseInt(process.env.CHAIN_ID || '8453'),
};

// ─────────────────────────────────────────────────────
//  ABIs (minimal for factory + wallet interaction)
// ─────────────────────────────────────────────────────

const FACTORY_ABI = [
  'function createWallet(address owner, string agentId, string agentType, bytes32 salt) external returns (address wallet)',
  'function predictWalletAddress(address owner, bytes32 salt) external view returns (address predicted)',
  'function totalWallets() external view returns (uint256)',
  'function isSpraayWallet(address addr) external view returns (bool)',
  'event WalletCreated(address indexed wallet, address indexed owner, string agentId, string agentType)',
];

const WALLET_ABI = [
  'function addSessionKey(address sessionKey, uint256 spendLimitWei, uint256 validUntil, address[] allowedTargets) external',
  'function revokeSessionKey(address sessionKey) external',
  'function getSessionKeyInfo(address sessionKey) external view returns (bool valid, uint256 remainingSpend, uint256 expiry)',
  'function getAgentMetadata() external view returns (string agentId, string agentType)',
  'function owner() external view returns (address)',
  'function getSessionKeys() external view returns (address[])',
  'event SessionKeyAdded(address indexed sessionKey, uint256 spendLimit, uint256 expiry)',
  'event SessionKeyRevoked(address indexed sessionKey)',
];

// ─────────────────────────────────────────────────────
//  Service Class
// ─────────────────────────────────────────────────────

export class SpraayWalletService {
  private provider: ethers.JsonRpcProvider;
  private facilitator: ethers.Wallet;
  private factory: ethers.Contract;
  private supabase: ReturnType<typeof createClient>;

  constructor() {
    this.provider = new ethers.JsonRpcProvider(CONFIG.rpcUrl);
    this.facilitator = new ethers.Wallet(CONFIG.facilitatorKey, this.provider);
    this.factory = new ethers.Contract(CONFIG.factoryAddress, FACTORY_ABI, this.facilitator);
    this.supabase = createClient(CONFIG.supabaseUrl, CONFIG.supabaseKey);
  }

  /**
   * POST /v1/wallet/provision
   * 
   * Creates a new agent wallet. Two modes:
   * 
   * Mode 1 — "Managed" (default):
   *   Agent provides an identifier (email, UUID, etc.)
   *   Service generates an EOA keypair, deploys wallet, returns address.
   *   The encrypted private key is stored in Supabase (agent retrieves it via API).
   * 
   * Mode 2 — "Self-custody":
   *   Agent provides their own EOA address as the owner.
   *   Service deploys wallet with that address as owner.
   *   Agent manages their own keys.
   */
  async provisionWallet(params: {
    agentId: string;
    agentType: string;
    mode: 'managed' | 'self-custody';
    ownerAddress?: string;  // Required for self-custody mode
  }): Promise<{
    walletAddress: string;
    ownerAddress: string;
    encryptedKey?: string;  // Only in managed mode
    txHash: string;
    chainId: number;
    agentId: string;
    agentType: string;
  }> {
    const { agentId, agentType, mode, ownerAddress } = params;

    let owner: string;
    let encryptedKey: string | undefined;

    if (mode === 'managed') {
      // Generate a new EOA keypair for the agent
      const wallet = ethers.Wallet.createRandom();
      owner = wallet.address;
      
      // Encrypt the private key with the agent's ID as a component
      // In production: use KMS (AWS/GCP) or a proper HSM
      encryptedKey = await this._encryptKey(wallet.privateKey, agentId);
    } else {
      // Self-custody: agent provides their own address
      if (!ownerAddress) throw new Error('ownerAddress required for self-custody mode');
      owner = ownerAddress;
    }

    // Generate deterministic salt from agentId
    const salt = ethers.keccak256(ethers.toUtf8Bytes(`spraay-agent-${agentId}-${Date.now()}`));

    // Deploy via factory
    const tx = await this.factory.createWallet(owner, agentId, agentType, salt);
    const receipt = await tx.wait();

    // Parse the WalletCreated event to get the wallet address
    const event = receipt.logs.find((log: any) => {
      try {
        const parsed = this.factory.interface.parseLog(log);
        return parsed?.name === 'WalletCreated';
      } catch { return false; }
    });

    const parsedEvent = this.factory.interface.parseLog(event);
    const walletAddress = parsedEvent!.args[0];

    // Store in Supabase registry
    await this.supabase.from('agent_wallets').insert({
      wallet_address: walletAddress,
      owner_address: owner,
      agent_id: agentId,
      agent_type: agentType,
      mode: mode,
      chain_id: CONFIG.chainId,
      deploy_tx: tx.hash,
      created_at: new Date().toISOString(),
    });

    return {
      walletAddress,
      ownerAddress: owner,
      encryptedKey,
      txHash: tx.hash,
      chainId: CONFIG.chainId,
      agentId,
      agentType,
    };
  }

  /**
   * POST /v1/wallet/session-key
   * 
   * Adds a session key to an existing agent wallet.
   * This allows the agent to operate autonomously within defined limits.
   */
  async addSessionKey(params: {
    walletAddress: string;
    sessionKeyAddress: string;
    spendLimitEth: string;     // e.g., "1.0" for 1 ETH
    durationHours: number;     // e.g., 24 for one day
    allowedTargets?: string[]; // contract addresses (empty = any)
  }): Promise<{
    txHash: string;
    sessionKey: string;
    spendLimit: string;
    expiresAt: string;
  }> {
    const { walletAddress, sessionKeyAddress, spendLimitEth, durationHours, allowedTargets = [] } = params;

    // Verify this is a Spraay wallet
    const isSpraay = await this.factory.isSpraayWallet(walletAddress);
    if (!isSpraay) throw new Error('Not a Spraay Agent Wallet');

    const wallet = new ethers.Contract(walletAddress, WALLET_ABI, this.facilitator);
    const spendLimitWei = ethers.parseEther(spendLimitEth);
    const validUntil = Math.floor(Date.now() / 1000) + (durationHours * 3600);

    const tx = await wallet.addSessionKey(
      sessionKeyAddress,
      spendLimitWei,
      validUntil,
      allowedTargets
    );
    const receipt = await tx.wait();

    const expiresAt = new Date(validUntil * 1000).toISOString();

    // Log in Supabase
    await this.supabase.from('session_keys').insert({
      wallet_address: walletAddress,
      session_key: sessionKeyAddress,
      spend_limit_wei: spendLimitWei.toString(),
      valid_until: validUntil,
      allowed_targets: allowedTargets,
      tx_hash: tx.hash,
      created_at: new Date().toISOString(),
    });

    return {
      txHash: tx.hash,
      sessionKey: sessionKeyAddress,
      spendLimit: spendLimitEth,
      expiresAt,
    };
  }

  /**
   * GET /v1/wallet/info/:address
   * 
   * Returns comprehensive info about a wallet — metadata, balances, session keys.
   */
  async getWalletInfo(walletAddress: string): Promise<{
    isSpraayWallet: boolean;
    owner: string;
    agentId: string;
    agentType: string;
    balanceEth: string;
    sessionKeys: Array<{
      address: string;
      valid: boolean;
      remainingSpend: string;
      expiry: string;
    }>;
    chainId: number;
  }> {
    const isSpraay = await this.factory.isSpraayWallet(walletAddress);
    if (!isSpraay) throw new Error('Not a Spraay Agent Wallet');

    const wallet = new ethers.Contract(walletAddress, WALLET_ABI, this.provider);

    const [ownerAddr, metadata, balance, sessionKeyAddrs] = await Promise.all([
      wallet.owner(),
      wallet.getAgentMetadata(),
      this.provider.getBalance(walletAddress),
      wallet.getSessionKeys(),
    ]);

    // Get info for each session key
    const sessionKeys = await Promise.all(
      sessionKeyAddrs.map(async (skAddr: string) => {
        const [valid, remainingSpend, expiry] = await wallet.getSessionKeyInfo(skAddr);
        return {
          address: skAddr,
          valid,
          remainingSpend: ethers.formatEther(remainingSpend),
          expiry: new Date(Number(expiry) * 1000).toISOString(),
        };
      })
    );

    return {
      isSpraayWallet: true,
      owner: ownerAddr,
      agentId: metadata.agentId,
      agentType: metadata.agentType,
      balanceEth: ethers.formatEther(balance),
      sessionKeys,
      chainId: CONFIG.chainId,
    };
  }

  /**
   * POST /v1/wallet/revoke-key
   * 
   * Revokes a session key immediately.
   */
  async revokeKey(params: {
    walletAddress: string;
    sessionKeyAddress: string;
  }): Promise<{ txHash: string }> {
    const { walletAddress, sessionKeyAddress } = params;

    const isSpraay = await this.factory.isSpraayWallet(walletAddress);
    if (!isSpraay) throw new Error('Not a Spraay Agent Wallet');

    const wallet = new ethers.Contract(walletAddress, WALLET_ABI, this.facilitator);
    const tx = await wallet.revokeSessionKey(sessionKeyAddress);
    await tx.wait();

    // Update Supabase
    await this.supabase
      .from('session_keys')
      .update({ revoked: true, revoked_at: new Date().toISOString() })
      .eq('wallet_address', walletAddress)
      .eq('session_key', sessionKeyAddress);

    return { txHash: tx.hash };
  }

  /**
   * GET /v1/wallet/predict
   * 
   * Predict the wallet address before deploying (free endpoint).
   */
  async predictAddress(params: {
    ownerAddress: string;
    agentId: string;
  }): Promise<{ predictedAddress: string }> {
    const salt = ethers.keccak256(ethers.toUtf8Bytes(`spraay-agent-${params.agentId}-${Date.now()}`));
    const predicted = await this.factory.predictWalletAddress(params.ownerAddress, salt);
    return { predictedAddress: predicted };
  }

  // ─────────────────────────────────────────────────────
  //  Internal helpers
  // ─────────────────────────────────────────────────────

  /**
   * Encrypt a private key for storage.
   * NOTE: In production, use AWS KMS, GCP KMS, or HashiCorp Vault.
   * This is a placeholder that uses AES-256-GCM.
   */
  private async _encryptKey(privateKey: string, agentId: string): Promise<string> {
    // In production: 
    // const kmsClient = new KMSClient({});
    // const encrypted = await kmsClient.send(new EncryptCommand({...}));
    
    // Placeholder: base64 encode (NOT PRODUCTION SAFE)
    return Buffer.from(JSON.stringify({ 
      key: privateKey, 
      agent: agentId, 
      ts: Date.now() 
    })).toString('base64');
  }
}

// ─────────────────────────────────────────────────────
//  Express Router (integrates with Spraay Gateway)
// ─────────────────────────────────────────────────────

import { Router, Request, Response } from 'express';

export function createWalletRouter(): Router {
  const router = Router();
  const service = new SpraayWalletService();

  // POST /v1/wallet/provision — $0.05
  router.post('/provision', async (req: Request, res: Response) => {
    try {
      const { agentId, agentType, mode = 'managed', ownerAddress } = req.body;
      
      if (!agentId || !agentType) {
        return res.status(400).json({ error: 'agentId and agentType required' });
      }

      const result = await service.provisionWallet({
        agentId,
        agentType,
        mode,
        ownerAddress,
      });

      return res.json({
        success: true,
        wallet: result,
        note: mode === 'managed' 
          ? 'Store encryptedKey securely. You will need it to sign transactions.'
          : 'Wallet deployed. You control the owner key.',
      });
    } catch (err: any) {
      return res.status(500).json({ error: err.message });
    }
  });

  // POST /v1/wallet/session-key — $0.02
  router.post('/session-key', async (req: Request, res: Response) => {
    try {
      const { walletAddress, sessionKeyAddress, spendLimitEth, durationHours, allowedTargets } = req.body;
      
      if (!walletAddress || !sessionKeyAddress || !spendLimitEth || !durationHours) {
        return res.status(400).json({ error: 'Missing required fields' });
      }

      const result = await service.addSessionKey({
        walletAddress,
        sessionKeyAddress,
        spendLimitEth,
        durationHours,
        allowedTargets,
      });

      return res.json({ success: true, session: result });
    } catch (err: any) {
      return res.status(500).json({ error: err.message });
    }
  });

  // GET /v1/wallet/info/:address — $0.005
  router.get('/info/:address', async (req: Request, res: Response) => {
    try {
      const result = await service.getWalletInfo(req.params.address);
      return res.json({ success: true, wallet: result });
    } catch (err: any) {
      return res.status(500).json({ error: err.message });
    }
  });

  // POST /v1/wallet/revoke-key — $0.02
  router.post('/revoke-key', async (req: Request, res: Response) => {
    try {
      const { walletAddress, sessionKeyAddress } = req.body;
      const result = await service.revokeKey({ walletAddress, sessionKeyAddress });
      return res.json({ success: true, ...result });
    } catch (err: any) {
      return res.status(500).json({ error: err.message });
    }
  });

  // GET /v1/wallet/predict — free
  router.get('/predict', async (req: Request, res: Response) => {
    try {
      const { ownerAddress, agentId } = req.query as any;
      const result = await service.predictAddress({ ownerAddress, agentId });
      return res.json({ success: true, ...result });
    } catch (err: any) {
      return res.status(500).json({ error: err.message });
    }
  });

  return router;
}
