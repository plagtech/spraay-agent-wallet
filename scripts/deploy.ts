import { ethers } from 'hardhat';

async function main() {
  const [deployer] = await ethers.getSigners();
  const nonce = await ethers.provider.getTransactionCount(deployer.address, 'pending');
  console.log('Deployer:', deployer.address);
  console.log('Nonce (pending):', nonce);
  console.log('Balance:', ethers.formatEther(await ethers.provider.getBalance(deployer.address)));

  console.log('\n1. Deploying implementation...');
  const Impl = await ethers.getContractFactory('SpraayAgentWallet');
  const impl = await Impl.deploy({ nonce: nonce });
  await impl.waitForDeployment();
  const implAddr = await impl.getAddress();
  console.log('   Implementation:', implAddr);

  console.log('\n2. Deploying factory...');
  const Factory = await ethers.getContractFactory('SpraayWalletFactory');
  const factory = await Factory.deploy(implAddr, { nonce: nonce + 1 });
  await factory.waitForDeployment();
  const factoryAddr = await factory.getAddress();
  console.log('   Factory:', factoryAddr);

  console.log('\n3. Creating demo wallet...');
  const salt = ethers.keccak256(ethers.toUtf8Bytes('demo-1'));
  const tx = await factory.createWallet(deployer.address, 'demo-001', 'eliza', salt, { nonce: nonce + 2 });
  await tx.wait();
  console.log('   Tx:', tx.hash);

  const total = await factory.totalWallets();
  console.log('   Total wallets:', total.toString());

  const w0 = await factory.walletAt(0);
  console.log('   Wallet #0:', w0);

  console.log('\n=== DONE ===');
  console.log('Implementation:', implAddr);
  console.log('Factory:', factoryAddr);
  console.log('Demo wallet:', w0);
}

main().then(() => process.exit(0)).catch(e => { console.error(e); process.exit(1); });