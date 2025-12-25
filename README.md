# 🛡️ ShadowSwap - MEV-Protected Private DEX

<div align="center">

![ShadowSwap Banner](https://img.shields.io/badge/ShadowSwap-MEV%20Protected-8b5cf6?style=for-the-badge&logo=ethereum)
![Zama FHE](https://img.shields.io/badge/Powered%20by-Zama%20FHE-yellow?style=for-the-badge)
![Solidity](https://img.shields.io/badge/Solidity-0.8.24-blue?style=for-the-badge&logo=solidity)
![React](https://img.shields.io/badge/React-18-61dafb?style=for-the-badge&logo=react)

**The first DEX with fully encrypted order book using Fully Homomorphic Encryption**

[Live Demo](https://shadowswap.vercel.app) • [Documentation](#documentation) • [Video Demo](#demo)

</div>

---

## 🎯 Problem Statement

### The $1.4B MEV Problem

In 2023 alone, MEV (Maximal Extractable Value) bots extracted over **$1.4 billion** from DeFi users through:

- **Front-running**: Bots see your pending transaction and place their order first
- **Sandwich attacks**: Bots place orders before AND after your trade
- **Liquidation hunting**: Bots target visible collateral positions

### Why Current Solutions Fail

| Solution | Problem |
|----------|---------|
| Private mempools | Still visible to block builders |
| Commit-reveal | Adds latency, poor UX |
| Batch auctions | Complex, limited adoption |

---

## 💡 Our Solution: FHE-Encrypted Order Book

ShadowSwap uses **Zama's Fully Homomorphic Encryption (fhEVM)** to encrypt order amounts directly on-chain.

### How It Works

```
┌─────────────────────────────────────────────────────────────────┐
│                        USER PLACES ORDER                         │
├─────────────────────────────────────────────────────────────────┤
│  1. User enters: Buy 100 WETH at $2000                          │
│  2. Amount (100) is ENCRYPTED using FHE before submission       │
│  3. On-chain order shows: Buy ??? WETH at $2000                 │
│  4. MEV bots see the order but CAN'T read the amount            │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                      ORDER MATCHING (FHE)                        │
├─────────────────────────────────────────────────────────────────┤
│  • Matching engine runs on ENCRYPTED data                       │
│  • FHE.lt(), FHE.add(), FHE.select() operations                │
│  • No one sees amounts until execution                          │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                        EXECUTION                                 │
├─────────────────────────────────────────────────────────────────┤
│  • Orders matched privately                                      │
│  • Only involved parties can decrypt their amounts              │
│  • Zero MEV extraction possible                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 🏗️ Architecture

```
shadowswap/
├── packages/
│   ├── hardhat/                    # Smart Contracts
│   │   └── contracts/
│   │       ├── ShadowSwap.sol      # Main DEX with FHE
│   │       └── MockToken.sol       # Test ERC20 tokens
│   │
│   ├── fhevm-sdk/                  # FHE Integration Layer
│   │   └── src/
│   │       ├── core/fhevm.ts       # FHEVM initialization
│   │       └── adapters/           # React hooks
│   │
│   └── react-showcase/             # Frontend Application
│       └── src/
│           ├── App.tsx             # Main dashboard
│           └── components/         # UI components
```

---

## 🔐 Smart Contract: Key Functions

### Encrypted Order Placement

```solidity
function placeOrder(
    address tokenIn,
    address tokenOut,
    externalEuint32 encryptedAmount,  // 🔐 FHE Encrypted!
    bytes calldata inputProof,
    uint256 minPrice,
    bool isBuyOrder
) external returns (uint256 orderId) {
    // Convert external encrypted input to internal
    euint32 amount = FHE.fromExternal(encryptedAmount, inputProof);
    
    // Store encrypted amount - invisible to everyone!
    orders[orderId].encryptedAmount = amount;
    
    // Grant access only to trader and contract
    FHE.allowThis(amount);
    FHE.allow(amount, msg.sender);
}
```

### Private Order Matching

```solidity
function matchOrders(uint256 buyOrderId, uint256 sellOrderId) external {
    // FHE comparison - happens on ENCRYPTED data!
    ebool buyIsSmaller = FHE.lt(
        buyOrder.encryptedAmount, 
        sellOrder.encryptedAmount
    );
    
    // Select minimum amount for execution
    euint32 executionAmount = FHE.select(
        buyIsSmaller, 
        buyOrder.encryptedAmount, 
        sellOrder.encryptedAmount
    );
    
    // Update remaining amounts (still encrypted!)
    buyOrder.encryptedAmount = FHE.sub(buyOrder.encryptedAmount, executionAmount);
}
```

---

## 🚀 Quick Start

### Prerequisites

- Node.js >= 18
- pnpm >= 8
- MetaMask wallet
- Sepolia testnet ETH

### Installation

```bash
# Clone repository
git clone https://github.com/yourusername/shadowswap.git
cd shadowswap

# Install dependencies
pnpm install

# Build SDK
pnpm run sdk:build
```

### Deploy Contracts

```bash
cd packages/hardhat

# Deploy to Sepolia
pnpm deploy:sepolia
```

### Run Frontend

```bash
cd packages/react-showcase
pnpm start
```

---

## 📊 Deployed Contracts (Sepolia)

| Contract | Address |
|----------|---------|
| **ShadowSwap** | `0xb90A4D94353B585a4008DeD5537d63f81c5dC5b6` |
| Mock WETH | `0xe3745F48499e22A7c51D1f28b98Defd9a5Fa7307` |
| Mock USDC | `0x9717c19ce8A002f54BE7FAEF63E80360cD259DAC` |

---

## 🎥 Demo Video Script

### Scene 1: The Problem (30 sec)
> "Every day, MEV bots extract millions from DeFi traders through front-running. When you place a large order, bots see it in the mempool and trade against you."

### Scene 2: Our Solution (30 sec)
> "ShadowSwap encrypts your order amounts using Zama's FHE technology. The order is visible on-chain, but the amount is completely hidden."

### Scene 3: Live Demo (60 sec)
1. Connect MetaMask (Sepolia)
2. Show FHE initialization
3. Place encrypted buy order
4. Show on-chain transaction - amount is encrypted bytes
5. Show order book - amounts show as "🔐 Encrypted"

### Scene 4: Technical Deep Dive (30 sec)
> "Under the hood, we use FHE operations like FHE.add() and FHE.lt() to match orders without ever decrypting the amounts."

---

## 🔬 Technical Innovation

### Why FHE > ZK for Order Books

| Feature | FHE (ShadowSwap) | ZK Proofs |
|---------|------------------|-----------|
| Computation on encrypted data | ✅ Yes | ❌ No |
| On-chain matching | ✅ Yes | ❌ Off-chain |
| Proof generation time | ✅ None | ❌ Slow |
| Complexity | ✅ Simple | ❌ Complex |

### FHE Operations Used

```solidity
FHE.fromExternal()  // Convert user input to encrypted
FHE.add()           // Add encrypted values
FHE.sub()           // Subtract encrypted values
FHE.lt()            // Compare encrypted values
FHE.select()        // Conditional selection
FHE.allow()         // Grant decryption access
```

---

## 🛣️ Roadmap

### Phase 1: MVP ✅
- [x] Encrypted order placement
- [x] Basic order matching
- [x] React frontend
- [x] Sepolia deployment

### Phase 2: Enhanced Features
- [ ] Limit order types
- [ ] Partial fills
- [ ] Order expiration
- [ ] Multi-token support

### Phase 3: Production
- [ ] Mainnet deployment
- [ ] Liquidity incentives
- [ ] Governance token
- [ ] Mobile app

---

## 🏆 Why This Matters

1. **Real Problem**: MEV extraction is a $1B+ annual problem
2. **Novel Solution**: First DEX using FHE for order privacy
3. **Working Demo**: Deployed on Sepolia with functional UI
4. **Scalable**: FHE performance improving 100x with hardware acceleration

---

## 👥 Team

Built for the **Zama FHE Bounty Program**

---

## 📄 License

MIT License - see [LICENSE](LICENSE)

---

<div align="center">

**Built with 🔐 using Zama's fhEVM technology**

[⬆ Back to Top](#-shadowswap---mev-protected-private-dex)

</div>
