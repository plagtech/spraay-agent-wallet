-- ═══════════════════════════════════════════════════════
--  Spraay Agent Wallet — Supabase Schema
--  Add these tables to your existing Spraay Supabase project
-- ═══════════════════════════════════════════════════════

-- Agent wallets registry
CREATE TABLE IF NOT EXISTS agent_wallets (
  id              UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  wallet_address  TEXT NOT NULL UNIQUE,
  owner_address   TEXT NOT NULL,
  agent_id        TEXT NOT NULL,
  agent_type      TEXT NOT NULL DEFAULT 'custom',
  mode            TEXT NOT NULL DEFAULT 'managed' CHECK (mode IN ('managed', 'self-custody')),
  chain_id        INTEGER NOT NULL DEFAULT 8453,
  deploy_tx       TEXT NOT NULL,
  status          TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'frozen', 'deactivated')),
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

-- Indexes for common queries
CREATE INDEX idx_agent_wallets_agent_id ON agent_wallets(agent_id);
CREATE INDEX idx_agent_wallets_owner ON agent_wallets(owner_address);
CREATE INDEX idx_agent_wallets_type ON agent_wallets(agent_type);
CREATE INDEX idx_agent_wallets_chain ON agent_wallets(chain_id);

-- Session keys registry
CREATE TABLE IF NOT EXISTS session_keys (
  id              UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  wallet_address  TEXT NOT NULL REFERENCES agent_wallets(wallet_address),
  session_key     TEXT NOT NULL,
  spend_limit_wei TEXT NOT NULL,
  valid_until     BIGINT NOT NULL,
  allowed_targets TEXT[] DEFAULT '{}',
  tx_hash         TEXT NOT NULL,
  revoked         BOOLEAN DEFAULT FALSE,
  revoked_at      TIMESTAMPTZ,
  created_at      TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_session_keys_wallet ON session_keys(wallet_address);
CREATE INDEX idx_session_keys_active ON session_keys(wallet_address) WHERE revoked = FALSE;

-- Wallet transactions log (for analytics + ProofLayer scoring)
CREATE TABLE IF NOT EXISTS wallet_transactions (
  id              UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  wallet_address  TEXT NOT NULL REFERENCES agent_wallets(wallet_address),
  tx_hash         TEXT NOT NULL,
  method          TEXT,          -- 'execute', 'executeBatch', etc.
  target          TEXT,
  value_wei       TEXT,
  session_key     TEXT,          -- NULL if owner signed directly
  status          TEXT DEFAULT 'confirmed' CHECK (status IN ('pending', 'confirmed', 'failed')),
  block_number    BIGINT,
  gas_used        BIGINT,
  created_at      TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_wallet_txs_wallet ON wallet_transactions(wallet_address);
CREATE INDEX idx_wallet_txs_session ON wallet_transactions(session_key);

-- Encrypted keys (managed mode only)
-- WARNING: In production, use AWS KMS / GCP KMS / HashiCorp Vault
-- This table is a fallback for dev/staging
CREATE TABLE IF NOT EXISTS managed_keys (
  id              UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  wallet_address  TEXT NOT NULL UNIQUE REFERENCES agent_wallets(wallet_address),
  encrypted_key   TEXT NOT NULL,
  key_version     INTEGER DEFAULT 1,
  created_at      TIMESTAMPTZ DEFAULT NOW()
);

-- Enable RLS (Row Level Security) on all tables
ALTER TABLE agent_wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE session_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE wallet_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE managed_keys ENABLE ROW LEVEL SECURITY;

-- Service role can do everything (for the gateway backend)
CREATE POLICY "service_role_all" ON agent_wallets FOR ALL 
  USING (auth.role() = 'service_role');
CREATE POLICY "service_role_all" ON session_keys FOR ALL 
  USING (auth.role() = 'service_role');
CREATE POLICY "service_role_all" ON wallet_transactions FOR ALL 
  USING (auth.role() = 'service_role');
CREATE POLICY "service_role_all" ON managed_keys FOR ALL 
  USING (auth.role() = 'service_role');

-- Updated_at trigger
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER agent_wallets_updated_at
  BEFORE UPDATE ON agent_wallets
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();
