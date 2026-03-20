/**
 * Spraay Agent Wallet — Deployment Script
 * 
 * Deploys the SpraayWalletFactory to Base.
 * The factory automatically deploys the implementation contract
 * in its constructor.
 * 
 * Usage:
 *   npx hardhat run scripts/deploy.ts --network base-sepolia
 *   npx hardhat run scripts/deploy.ts --network base
 */

import { ethers } from 'hardhat';

async function main() {
  const [deployer] = await ethers.getSigners();
  
  console.log('═══════════════════════════════════════════');
  console.log('  💧 Spraay Agent Wallet — Deployment');
  console.log('═══════════════════════════════════════════');
  console.log(`  Deployer:  ${deployer.address}`);
  console.log(`  Network:   ${(await ethers.provider.getNetwork()).name}`);
  console.log(`  Chain ID:  ${(await ethers.provider.getNetwork()).chainId}`);
  console.log(`  Balance:   ${ethers.formatEther(await ethers.provider.getBalance(deployer.address))} ETH`);
  console.log('═══════════════════════════════════════════');

  // Deploy the factory (which deploys the implementation in its constructor)
  console.log('\n📦 Deploying SpraayWalletFactory...');
  const Factory = await ethers.getContractFactory('SpraayWalletFactory');
  const factory = await Factory.deploy();
  await factory.waitForDeployment();
  
  const factoryAddress = await factory.getAddress();
  console.log(`  ✅ Factory deployed:        ${factoryAddress}`);

  // Get the implementation address
  const implAddress = await factory.walletImplementation();
  console.log(`  ✅ Implementation deployed: ${implAddress}`);

  // Verify the factory is working by checking total wallets
  const total = await factory.totalWallets();
  console.log(`  ✅ Total wallets:           ${total}`);

  // Test: Create a demo wallet
  console.log('\n🧪 Creating demo agent wallet...');
  const salt = ethers.keccak256(ethers.toUtf8Bytes('spraay-demo-agent'));
  const tx = await factory.createWallet(
    deployer.address,
    'demo-agent-001',
    'custom',
    salt
  );
  const receipt = await tx.wait();
  
  // Parse the event
  const event = receipt.logs.find((log: any) => {
    try {
      const parsed = factory.interface.parseLog(log);
      return parsed?.name === 'WalletCreated';
    } catch { return false; }
  });
  
  if (event) {
    const parsed = factory.interface.parseLog(event);
    const walletAddr = parsed!.args[0];
    console.log(`  ✅ Demo wallet created:     ${walletAddr}`);
    console.log(`  ✅ Is Spraay wallet:        ${await factory.isSpraayWallet(walletAddr)}`);
  }

  const totalAfter = await factory.totalWallets();
  console.log(`  ✅ Total wallets now:       ${totalAfter}`);

  console.log('\n═══════════════════════════════════════════');
  console.log('  DEPLOYMENT COMPLETE');
  console.log('═══════════════════════════════════════════');
  console.log(`  Factory:        ${factoryAddress}`);
  console.log(`  Implementation: ${implAddress}`);
  console.log('');
  console.log('  Next steps:');
  console.log('  1. Verify on Basescan:');
  console.log(`     npx hardhat verify --network base ${factoryAddress}`);
  console.log('  2. Set FACTORY_ADDRESS in your .env');
  console.log('  3. Add wallet routes to Spraay gateway');
  console.log('  4. Run the Supabase schema migration');
  console.log('═══════════════════════════════════════════');
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
