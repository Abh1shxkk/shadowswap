# ShadowSwap Technical Whitepaper

## Abstract

ShadowSwap introduces a novel approach to decentralized exchange design using Fully Homomorphic Encryption (FHE) to create a private order book that eliminates Maximal Extractable Value (MEV) extraction. By encrypting order amounts on-chain while allowing computation on encrypted data, ShadowSwap provides the first truly MEV-resistant trading experience without sacrificing decentralization or transparency.

---

## 1. Introduction

### 1.1 The MEV Problem

Maximal Extractable Value (MEV) represents the profit that can be extracted by reordering, inserting, or censoring transactions within a block. In 2023, MEV bots extracted over $1.4 billion from Ethereum users through various strategies:

- **Front-running**: Observing pending transactions and placing orders ahead of them
- **Back-running**: Placing orders immediately after large trades to capture price impact
- **Sandwich attacks**: Combining front and back-running to extract maximum value

### 1.2 Current Solutions and Limitations

| Solution | Mechanism | Limitation |
|----------|-----------|------------|
| Private Mempools | Hide transactions from public mempool | Block builders still see transactions |
| Commit-Reveal | Two-phase order submission | Adds latency, poor UX |
| Batch Auctions | Aggregate orders into batches | Complex, limited adoption |
| MEV-Share | Redistribute MEV to users | Doesn't eliminate MEV |

### 1.3 Our Approach

ShadowSwap uses Zama's fhEVM to encrypt order amounts directly on the blockchain. Unlike other solutions, FHE allows computation on encrypted data, enabling order matching without ever revealing the underlying amounts.

---

## 2. Technical Architecture

### 2.1 System Overview

```
┌─────────────────────────────────────────────────────────────┐
│                      USER INTERFACE                          │
│  • Connect Wallet                                            │
│  • Enter Order Details                                       │
│  • Sign Transaction                                          │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                    FHE ENCRYPTION LAYER                      │
│  • Initialize FHEVM Instance                                 │
│  • Create Encrypted Input                                    │
│  • Generate Zero-Knowledge Proof                             │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                   SMART CONTRACT LAYER                       │
│  • Validate Encrypted Input                                  │
│  • Store Encrypted Order                                     │
│  • Execute FHE Operations                                    │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                    ZAMA KMS NETWORK                          │
│  • Key Management                                            │
│  • Decryption Requests                                       │
│  • Threshold Signatures                                      │
└─────────────────────────────────────────────────────────────┘
```

### 2.2 Encryption Flow

1. **Client-Side Encryption**
   ```javascript
   const inputHandle = fhe.createEncryptedInput(contractAddress, userAddress);
   inputHandle.add32(orderAmount);
   const { encryptedData, proof } = await inputHandle.encrypt();
   ```

2. **On-Chain Validation**
   ```solidity
   euint32 amount = FHE.fromExternal(encryptedAmount, inputProof);
   ```

3. **Access Control**
   ```solidity
   FHE.allowThis(amount);      // Contract can compute
   FHE.allow(amount, trader);  // Trader can decrypt
   ```

### 2.3 Order Matching Algorithm

```solidity
function matchOrders(uint256 buyOrderId, uint256 sellOrderId) external {
    Order storage buyOrder = orders[buyOrderId];
    Order storage sellOrder = orders[sellOrderId];
    
    // Step 1: Compare encrypted amounts
    ebool buyIsSmaller = FHE.lt(
        buyOrder.encryptedAmount, 
        sellOrder.encryptedAmount
    );
    
    // Step 2: Determine execution amount (minimum of both)
    euint32 executionAmount = FHE.select(
        buyIsSmaller, 
        buyOrder.encryptedAmount, 
        sellOrder.encryptedAmount
    );
    
    // Step 3: Update remaining amounts
    buyOrder.encryptedAmount = FHE.sub(
        buyOrder.encryptedAmount, 
        executionAmount
    );
    sellOrder.encryptedAmount = FHE.sub(
        sellOrder.encryptedAmount, 
        executionAmount
    );
    
    // Step 4: Grant access to execution amount
    FHE.allow(executionAmount, buyOrder.trader);
    FHE.allow(executionAmount, sellOrder.trader);
}
```

---

## 3. Security Analysis

### 3.1 Threat Model

| Threat | Mitigation |
|--------|------------|
| MEV Bots | Order amounts encrypted, invisible to bots |
| Malicious Validators | Cannot decrypt without KMS threshold |
| Front-running | Amount unknown, cannot calculate profit |
| Information Leakage | Only price visible, amount hidden |

### 3.2 Cryptographic Guarantees

- **Semantic Security**: Encrypted values are computationally indistinguishable
- **Threshold Decryption**: Requires multiple KMS signers to decrypt
- **Zero-Knowledge Proofs**: Input validity proven without revealing values

### 3.3 Trust Assumptions

1. Zama KMS network operates honestly (threshold assumption)
2. FHE scheme is secure (TFHE security)
3. Ethereum consensus is secure

---

## 4. Performance Considerations

### 4.1 Gas Costs

| Operation | Estimated Gas |
|-----------|---------------|
| Place Order | ~200,000 |
| Match Orders | ~350,000 |
| Cancel Order | ~50,000 |

### 4.2 Latency

- Encryption: ~100ms (client-side)
- Transaction confirmation: ~12s (Ethereum block time)
- Decryption request: ~2-5s (KMS network)

### 4.3 Scalability

Current limitations:
- FHE operations are computationally expensive
- Order matching is O(n) for n orders

Future optimizations:
- GPU acceleration for FHE (100x improvement expected)
- Batch order matching
- Layer 2 deployment

---

## 5. Economic Model

### 5.1 Fee Structure

| Action | Fee |
|--------|-----|
| Place Order | 0.1% of trade value |
| Cancel Order | Free |
| Match Orders | 0.05% (paid by matcher) |

### 5.2 Incentive Alignment

- **Traders**: Pay small fee for MEV protection
- **Matchers**: Earn fees for matching orders
- **Protocol**: Accumulates fees for development

---

## 6. Comparison with Alternatives

| Feature | ShadowSwap | Uniswap | 1inch Fusion | CoW Protocol |
|---------|------------|---------|--------------|--------------|
| MEV Protection | ✅ Full | ❌ None | ⚠️ Partial | ⚠️ Partial |
| On-chain Matching | ✅ Yes | ✅ Yes | ❌ No | ❌ No |
| Order Privacy | ✅ Amount hidden | ❌ Visible | ⚠️ Delayed | ⚠️ Batched |
| Decentralization | ✅ Full | ✅ Full | ⚠️ Relayers | ⚠️ Solvers |

---

## 7. Future Work

### 7.1 Short Term (3-6 months)
- Limit order types
- Partial fill support
- Multi-token pairs

### 7.2 Medium Term (6-12 months)
- Mainnet deployment
- Liquidity mining program
- Cross-chain support

### 7.3 Long Term (12+ months)
- Decentralized governance
- Custom FHE circuits
- Hardware acceleration integration

---

## 8. Conclusion

ShadowSwap demonstrates that FHE can solve the MEV problem in a fundamentally different way than existing solutions. By encrypting order amounts while maintaining the ability to compute on them, we achieve true order privacy without sacrificing decentralization or introducing trusted intermediaries.

---

## References

1. Zama. "fhEVM: Confidential Smart Contracts on Ethereum." 2024.
2. Flashbots. "MEV Explore." https://explore.flashbots.net
3. Daian et al. "Flash Boys 2.0." IEEE S&P 2020.
4. TFHE. "Fast Fully Homomorphic Encryption over the Torus." 2018.

---

## Appendix A: Contract Addresses

### Sepolia Testnet

```
ShadowSwap: 0xb90A4D94353B585a4008DeD5537d63f81c5dC5b6
Mock WETH:  0xe3745F48499e22A7c51D1f28b98Defd9a5Fa7307
Mock USDC:  0x9717c19ce8A002f54BE7FAEF63E80360cD259DAC
```

---

## Appendix B: API Reference

### Place Order

```typescript
async function placeOrder(
  tokenIn: string,
  tokenOut: string,
  amount: number,      // Will be encrypted
  minPrice: string,
  isBuyOrder: boolean
): Promise<string>     // Returns transaction hash
```

### Get Orders

```typescript
async function getOrders(): Promise<Order[]>

interface Order {
  id: number;
  trader: string;
  tokenIn: string;
  tokenOut: string;
  minPrice: string;
  timestamp: number;
  isActive: boolean;
  isBuyOrder: boolean;
  // Note: encryptedAmount not exposed
}
```

---

*Last Updated: December 2024*
*Version: 1.0.0*
