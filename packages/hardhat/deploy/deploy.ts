import hre from "hardhat";

async function main() {
  console.log("🚀 Deploying ShadowSwap V2 contracts...\n");
  
  const [deployer] = await hre.ethers.getSigners();
  console.log(`Deployer: ${deployer.address}\n`);

  // Deploy MockToken contracts for testing
  console.log("📦 Deploying Mock WETH...");
  const MockToken = await hre.ethers.getContractFactory("MockToken");
  const weth = await MockToken.deploy("Wrapped Ether", "WETH");
  await weth.waitForDeployment();
  const wethAddress = await weth.getAddress();
  console.log(`   ✅ Mock WETH: ${wethAddress}`);

  console.log("📦 Deploying Mock USDC...");
  const usdc = await MockToken.deploy("USD Coin", "USDC");
  await usdc.waitForDeployment();
  const usdcAddress = await usdc.getAddress();
  console.log(`   ✅ Mock USDC: ${usdcAddress}`);

  console.log("📦 Deploying Mock DAI...");
  const dai = await MockToken.deploy("Dai Stablecoin", "DAI");
  await dai.waitForDeployment();
  const daiAddress = await dai.getAddress();
  console.log(`   ✅ Mock DAI: ${daiAddress}`);

  // Deploy ShadowSwapV2 contract
  console.log("\n🔐 Deploying ShadowSwapV2 contract...");
  const ShadowSwapV2 = await hre.ethers.getContractFactory("ShadowSwapV2");
  const shadowSwapV2 = await ShadowSwapV2.deploy();
  await shadowSwapV2.waitForDeployment();
  const shadowSwapV2Address = await shadowSwapV2.getAddress();
  console.log(`   ✅ ShadowSwapV2: ${shadowSwapV2Address}`);

  // Add supported tokens (these don't use FHE)
  console.log("\n⚙️  Configuring tokens...");
  try {
    const tx1 = await shadowSwapV2.addToken(wethAddress);
    await tx1.wait();
    const tx2 = await shadowSwapV2.addToken(usdcAddress);
    await tx2.wait();
    const tx3 = await shadowSwapV2.addToken(daiAddress);
    await tx3.wait();
    console.log("   ✅ Tokens added!");
  } catch (e: any) {
    console.log("   ⚠️  Token config skipped (can be done later):", e.message?.slice(0, 50));
  }

  // Deploy ShadowToken (Governance) - no FHE dependency
  console.log("\n🏛️  Deploying ShadowToken (Governance)...");
  const ShadowToken = await hre.ethers.getContractFactory("ShadowToken");
  const shadowToken = await ShadowToken.deploy(deployer.address);
  await shadowToken.waitForDeployment();
  const shadowTokenAddress = await shadowToken.getAddress();
  console.log(`   ✅ ShadowToken: ${shadowTokenAddress}`);

  // Deploy legacy ShadowSwap for backward compatibility
  console.log("\n📦 Deploying ShadowSwap (Legacy)...");
  const ShadowSwap = await hre.ethers.getContractFactory("ShadowSwap");
  const shadowSwap = await ShadowSwap.deploy();
  await shadowSwap.waitForDeployment();
  const shadowSwapAddress = await shadowSwap.getAddress();
  console.log(`   ✅ ShadowSwap: ${shadowSwapAddress}`);

  // Add supported tokens to legacy contract
  try {
    const tx1 = await shadowSwap.addSupportedToken(wethAddress);
    await tx1.wait();
    const tx2 = await shadowSwap.addSupportedToken(usdcAddress);
    await tx2.wait();
    console.log("   ✅ Legacy tokens configured!");
  } catch (e: any) {
    console.log("   ⚠️  Legacy token config skipped:", e.message?.slice(0, 50));
  }

  // Deploy other contracts
  console.log("\n📦 Deploying additional contracts...");
  
  try {
    const FHECounter = await hre.ethers.getContractFactory("FHECounter");
    const fheCounter = await FHECounter.deploy();
    await fheCounter.waitForDeployment();
    const counterAddress = await fheCounter.getAddress();
    console.log(`   ✅ FHECounter: ${counterAddress}`);
  } catch (e) {
    console.log("   ⚠️  FHECounter skipped");
  }
  
  try {
    const ReviewCardsFHE = await hre.ethers.getContractFactory("ReviewCardsFHE");
    const reviewCards = await ReviewCardsFHE.deploy();
    await reviewCards.waitForDeployment();
    const reviewCardsAddress = await reviewCards.getAddress();
    console.log(`   ✅ ReviewCardsFHE: ${reviewCardsAddress}`);
  } catch (e) {
    console.log("   ⚠️  ReviewCardsFHE skipped");
  }
  
  try {
    const SimpleVoting = await hre.ethers.getContractFactory("SimpleVoting_uint32");
    const simpleVoting = await SimpleVoting.deploy();
    await simpleVoting.waitForDeployment();
    const votingAddress = await simpleVoting.getAddress();
    console.log(`   ✅ SimpleVoting: ${votingAddress}`);
  } catch (e) {
    console.log("   ⚠️  SimpleVoting skipped");
  }
  
  console.log("\n" + "═".repeat(60));
  console.log("                    DEPLOYMENT SUMMARY");
  console.log("═".repeat(60));
  console.log(`\n🔐 ShadowSwapV2:    ${shadowSwapV2Address}`);
  console.log(`🏛️  ShadowToken:     ${shadowTokenAddress}`);
  console.log(`📦 ShadowSwap:      ${shadowSwapAddress}`);
  console.log(`\n💰 Mock WETH:       ${wethAddress}`);
  console.log(`💵 Mock USDC:       ${usdcAddress}`);
  console.log(`💶 Mock DAI:        ${daiAddress}`);
  console.log("\n" + "═".repeat(60));
  
  console.log("\n⚠️  UPDATE CONTRACT_ADDRESSES in App.tsx:");
  console.log(`
const CONTRACT_ADDRESSES = {
  SHADOWSWAP_V2: '${shadowSwapV2Address}',
  SHADOW_TOKEN: '${shadowTokenAddress}',
  SHADOWSWAP: '${shadowSwapAddress}',
  WETH: '${wethAddress}',
  USDC: '${usdcAddress}',
  DAI: '${daiAddress}',
};
`);
}

export default main;
