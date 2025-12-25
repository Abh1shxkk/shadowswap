import React, { useState, useEffect } from 'react';
import { ethers } from 'ethers';
import { useDecrypt, useEncrypt, useContract } from '@fhevm-sdk';

// Contract configuration - DEPLOYED ON SEPOLIA
const CONTRACT_ADDRESSES = {
  31337: '0x0000000000000000000000000000000000000000', // Local Hardhat
  11155111: '0xb90A4D94353B585a4008DeD5537d63f81c5dC5b6', // Sepolia - LIVE!
}

// Token addresses on Sepolia
const TOKEN_ADDRESSES = {
  WETH: '0xe3745F48499e22A7c51D1f28b98Defd9a5Fa7307',
  USDC: '0x9717c19ce8A002f54BE7FAEF63E80360cD259DAC',
}

// Mock token addresses for demo
const MOCK_TOKENS = {
  WETH: { symbol: 'WETH', name: 'Wrapped Ether', decimals: 18 },
  USDC: { symbol: 'USDC', name: 'USD Coin', decimals: 6 },
  DAI: { symbol: 'DAI', name: 'Dai Stablecoin', decimals: 18 },
}

const CONTRACT_ABI = [
  {
    inputs: [{ internalType: "address", name: "token", type: "address" }],
    name: "addSupportedToken",
    outputs: [],
    stateMutability: "nonpayable",
    type: "function",
  },
  {
    inputs: [
      { internalType: "address", name: "tokenIn", type: "address" },
      { internalType: "address", name: "tokenOut", type: "address" },
      { internalType: "externalEuint32", name: "encryptedAmount", type: "bytes32" },
      { internalType: "bytes", name: "inputProof", type: "bytes" },
      { internalType: "uint256", name: "minPrice", type: "uint256" },
      { internalType: "bool", name: "isBuyOrder", type: "bool" },
    ],
    name: "placeOrder",
    outputs: [{ internalType: "uint256", name: "orderId", type: "uint256" }],
    stateMutability: "nonpayable",
    type: "function",
  },
  {
    inputs: [
      { internalType: "uint256", name: "buyOrderId", type: "uint256" },
      { internalType: "uint256", name: "sellOrderId", type: "uint256" },
    ],
    name: "matchOrders",
    outputs: [],
    stateMutability: "nonpayable",
    type: "function",
  },
  {
    inputs: [{ internalType: "uint256", name: "orderId", type: "uint256" }],
    name: "cancelOrder",
    outputs: [],
    stateMutability: "nonpayable",
    type: "function",
  },
  {
    inputs: [{ internalType: "address", name: "user", type: "address" }],
    name: "getUserOrders",
    outputs: [{ internalType: "uint256[]", name: "", type: "uint256[]" }],
    stateMutability: "view",
    type: "function",
  },
  {
    inputs: [{ internalType: "uint256", name: "orderId", type: "uint256" }],
    name: "getOrder",
    outputs: [
      { internalType: "address", name: "trader", type: "address" },
      { internalType: "address", name: "tokenIn", type: "address" },
      { internalType: "address", name: "tokenOut", type: "address" },
      { internalType: "uint256", name: "minPrice", type: "uint256" },
      { internalType: "uint256", name: "timestamp", type: "uint256" },
      { internalType: "bool", name: "isActive", type: "bool" },
      { internalType: "bool", name: "isBuyOrder", type: "bool" },
    ],
    stateMutability: "view",
    type: "function",
  },
  {
    inputs: [{ internalType: "uint256", name: "orderId", type: "uint256" }],
    name: "getEncryptedAmount",
    outputs: [{ internalType: "euint32", name: "", type: "bytes32" }],
    stateMutability: "view",
    type: "function",
  },
  {
    inputs: [],
    name: "orderCount",
    outputs: [{ internalType: "uint256", name: "", type: "uint256" }],
    stateMutability: "view",
    type: "function",
  },
];

interface Order {
  id: number;
  trader: string;
  tokenIn: string;
  tokenOut: string;
  minPrice: string;
  timestamp: number;
  isActive: boolean;
  isBuyOrder: boolean;
  encryptedAmount?: string;
}

interface ShadowSwapProps {
  account: string;
  chainId: number;
  isConnected: boolean;
  fhevmStatus: 'idle' | 'loading' | 'ready' | 'error';
  onMessage: (message: string) => void;
}

export default function ShadowSwap({ account, chainId, isConnected, fhevmStatus, onMessage }: ShadowSwapProps) {
  // Form state
  const [tokenIn, setTokenIn] = useState('WETH');
  const [tokenOut, setTokenOut] = useState('USDC');
  const [amount, setAmount] = useState('');
  const [minPrice, setMinPrice] = useState('');
  const [isBuyOrder, setIsBuyOrder] = useState(true);
  
  // Orders state
  const [orders, setOrders] = useState<Order[]>([]);
  const [userOrders, setUserOrders] = useState<number[]>([]);
  const [isProcessing, setIsProcessing] = useState(false);
  const [selectedOrder, setSelectedOrder] = useState<number | null>(null);

  const contractAddress = CONTRACT_ADDRESSES[chainId as keyof typeof CONTRACT_ADDRESSES] || '';
  
  // Hooks
  const { encrypt, isEncrypting } = useEncrypt();
  const { decrypt, isDecrypting } = useDecrypt();
  const { contract: readContract } = useContract(contractAddress, CONTRACT_ABI);

  // Load orders on mount
  useEffect(() => {
    if (isConnected && readContract && contractAddress) {
      loadOrders();
    }
  }, [isConnected, readContract, contractAddress]);


  // Load all orders
  const loadOrders = async () => {
    if (!readContract) return;
    
    try {
      const count = await readContract.orderCount();
      const loadedOrders: Order[] = [];
      
      for (let i = 0; i < Number(count); i++) {
        const order = await readContract.getOrder(i);
        loadedOrders.push({
          id: i,
          trader: order[0],
          tokenIn: order[1],
          tokenOut: order[2],
          minPrice: ethers.formatUnits(order[3], 18),
          timestamp: Number(order[4]),
          isActive: order[5],
          isBuyOrder: order[6],
        });
      }
      
      setOrders(loadedOrders);
      
      // Get user's orders
      const userOrderIds = await readContract.getUserOrders(account);
      setUserOrders(userOrderIds.map((id: bigint) => Number(id)));
    } catch (error) {
      console.error('Failed to load orders:', error);
    }
  };

  // Place encrypted order
  const placeOrder = async () => {
    if (!isConnected || !contractAddress || !window.ethereum || !amount || !minPrice) {
      onMessage('Please fill all fields');
      return;
    }
    
    try {
      setIsProcessing(true);
      onMessage('🔐 Encrypting your order amount...');
      
      const provider = new ethers.BrowserProvider(window.ethereum);
      const signer = await provider.getSigner();
      const contract = new ethers.Contract(contractAddress, CONTRACT_ABI, signer);
      
      // Encrypt the amount - THIS IS THE MAGIC!
      // MEV bots can't see this value
      const amountValue = parseInt(amount);
      const encryptedInput = await encrypt(contractAddress, account, amountValue);
      
      onMessage('📝 Placing encrypted order...');
      
      // Use actual deployed token addresses
      const tokenAddresses: Record<string, string> = {
        WETH: TOKEN_ADDRESSES.WETH,
        USDC: TOKEN_ADDRESSES.USDC,
        DAI: TOKEN_ADDRESSES.WETH, // Using WETH as placeholder for DAI
      };
      
      const tokenInAddr = tokenAddresses[tokenIn] || ethers.ZeroAddress;
      const tokenOutAddr = tokenAddresses[tokenOut] || ethers.ZeroAddress;
      const priceWei = ethers.parseUnits(minPrice, 18);
      
      const tx = await contract.placeOrder(
        tokenInAddr,
        tokenOutAddr,
        encryptedInput.encryptedData,
        encryptedInput.proof,
        priceWei,
        isBuyOrder
      );
      
      onMessage('⏳ Waiting for confirmation...');
      await tx.wait();
      
      onMessage('✅ Order placed! Amount is encrypted and hidden from MEV bots!');
      
      // Refresh orders
      await loadOrders();
      
      // Clear form
      setAmount('');
      setMinPrice('');
      
      setTimeout(() => onMessage(''), 5000);
    } catch (error: any) {
      console.error('Place order failed:', error);
      onMessage(`❌ Failed: ${error.message || 'Unknown error'}`);
    } finally {
      setIsProcessing(false);
    }
  };

  // Cancel order
  const cancelOrder = async (orderId: number) => {
    if (!window.ethereum || !contractAddress) return;
    
    try {
      setIsProcessing(true);
      onMessage('Cancelling order...');
      
      const provider = new ethers.BrowserProvider(window.ethereum);
      const signer = await provider.getSigner();
      const contract = new ethers.Contract(contractAddress, CONTRACT_ABI, signer);
      
      const tx = await contract.cancelOrder(orderId);
      await tx.wait();
      
      onMessage('✅ Order cancelled!');
      await loadOrders();
      
      setTimeout(() => onMessage(''), 3000);
    } catch (error: any) {
      console.error('Cancel failed:', error);
      onMessage(`❌ Failed: ${error.message}`);
    } finally {
      setIsProcessing(false);
    }
  };

  // Decrypt order amount (only for your own orders)
  const decryptOrderAmount = async (orderId: number) => {
    if (!readContract || !window.ethereum || !contractAddress) return;
    
    try {
      onMessage('🔓 Decrypting your order amount...');
      
      const encryptedHandle = await readContract.getEncryptedAmount(orderId);
      
      const provider = new ethers.BrowserProvider(window.ethereum);
      const signer = await provider.getSigner();
      
      const decryptedAmount = await decrypt(encryptedHandle, contractAddress, signer);
      
      onMessage(`✅ Your order amount: ${decryptedAmount}`);
      setTimeout(() => onMessage(''), 5000);
    } catch (error: any) {
      console.error('Decrypt failed:', error);
      onMessage(`❌ Decryption failed: ${error.message}`);
    }
  };

  if (!isConnected || fhevmStatus !== 'ready') {
    return null;
  }

  return (
    <div className="glass-card p-8 hover:border-[#FFEB3B] transition-all duration-300">
      {/* Header */}
      <div className="flex items-center gap-3 mb-6">
        <div className="w-10 h-10 bg-gradient-to-br from-purple-500 to-pink-500 rounded-lg flex items-center justify-center">
          <svg className="w-6 h-6 text-white" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" d="M13 10V3L4 14h7v7l9-11h-7z"/>
          </svg>
        </div>
        <div>
          <h2 className="text-2xl font-bold text-white">ShadowSwap</h2>
          <p className="text-gray-400 text-sm">MEV-Protected Private DEX</p>
        </div>
      </div>

      {/* Info Banner */}
      <div className="mb-6 p-4 bg-gradient-to-r from-purple-500/10 to-pink-500/10 border border-purple-500/30 rounded-lg">
        <div className="flex items-start gap-3">
          <svg className="w-5 h-5 text-purple-400 mt-0.5" fill="currentColor" viewBox="0 0 20 20">
            <path fillRule="evenodd" d="M18 10a8 8 0 11-16 0 8 8 0 0116 0zm-7-4a1 1 0 11-2 0 1 1 0 012 0zM9 9a1 1 0 000 2v3a1 1 0 001 1h1a1 1 0 100-2v-3a1 1 0 00-1-1H9z" clipRule="evenodd"/>
          </svg>
          <div>
            <p className="text-purple-300 text-sm font-medium">🛡️ MEV Protection Active</p>
            <p className="text-gray-400 text-xs mt-1">
              Your order amounts are encrypted using FHE. MEV bots cannot see your trade size until execution!
            </p>
          </div>
        </div>
      </div>


      {/* Place Order Form */}
      <div className="space-y-4 mb-8">
        <h3 className="text-lg font-semibold text-white flex items-center gap-2">
          <svg className="w-5 h-5 text-[#FFEB3B]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" d="M12 6v6m0 0v6m0-6h6m-6 0H6"/>
          </svg>
          Place Encrypted Order
        </h3>

        {/* Order Type Toggle */}
        <div className="flex gap-2">
          <button
            onClick={() => setIsBuyOrder(true)}
            className={`flex-1 py-2 px-4 rounded-lg font-medium transition-all ${
              isBuyOrder 
                ? 'bg-green-500 text-white' 
                : 'bg-[#1A1A1A] text-gray-400 hover:bg-[#2A2A2A]'
            }`}
          >
            🟢 Buy
          </button>
          <button
            onClick={() => setIsBuyOrder(false)}
            className={`flex-1 py-2 px-4 rounded-lg font-medium transition-all ${
              !isBuyOrder 
                ? 'bg-red-500 text-white' 
                : 'bg-[#1A1A1A] text-gray-400 hover:bg-[#2A2A2A]'
            }`}
          >
            🔴 Sell
          </button>
        </div>

        {/* Token Selection */}
        <div className="grid grid-cols-2 gap-4">
          <div>
            <label className="text-gray-400 text-sm mb-1 block">From Token</label>
            <select
              value={tokenIn}
              onChange={(e) => setTokenIn(e.target.value)}
              className="w-full bg-[#1A1A1A] border border-[#2A2A2A] rounded-lg px-4 py-3 text-white focus:border-[#FFEB3B] focus:outline-none"
            >
              {Object.entries(MOCK_TOKENS).map(([key, token]) => (
                <option key={key} value={key}>{token.symbol}</option>
              ))}
            </select>
          </div>
          <div>
            <label className="text-gray-400 text-sm mb-1 block">To Token</label>
            <select
              value={tokenOut}
              onChange={(e) => setTokenOut(e.target.value)}
              className="w-full bg-[#1A1A1A] border border-[#2A2A2A] rounded-lg px-4 py-3 text-white focus:border-[#FFEB3B] focus:outline-none"
            >
              {Object.entries(MOCK_TOKENS).map(([key, token]) => (
                <option key={key} value={key}>{token.symbol}</option>
              ))}
            </select>
          </div>
        </div>

        {/* Amount Input */}
        <div>
          <label className="text-gray-400 text-sm mb-1 block">
            Amount <span className="text-purple-400">(🔐 Will be encrypted)</span>
          </label>
          <input
            type="number"
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
            placeholder="Enter amount..."
            className="w-full bg-[#1A1A1A] border border-[#2A2A2A] rounded-lg px-4 py-3 text-white placeholder-gray-500 focus:border-[#FFEB3B] focus:outline-none"
          />
        </div>

        {/* Min Price Input */}
        <div>
          <label className="text-gray-400 text-sm mb-1 block">Minimum Price</label>
          <input
            type="number"
            value={minPrice}
            onChange={(e) => setMinPrice(e.target.value)}
            placeholder="Min acceptable price..."
            className="w-full bg-[#1A1A1A] border border-[#2A2A2A] rounded-lg px-4 py-3 text-white placeholder-gray-500 focus:border-[#FFEB3B] focus:outline-none"
          />
        </div>

        {/* Submit Button */}
        <button
          onClick={placeOrder}
          disabled={isProcessing || isEncrypting || !amount || !minPrice}
          className="w-full btn-primary py-4 text-lg font-bold"
        >
          {isProcessing || isEncrypting ? (
            <span className="flex items-center justify-center gap-2">
              <svg className="w-5 h-5 animate-spin" fill="none" viewBox="0 0 24 24">
                <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"/>
                <path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"/>
              </svg>
              {isEncrypting ? 'Encrypting...' : 'Processing...'}
            </span>
          ) : (
            <span className="flex items-center justify-center gap-2">
              🔐 Place Encrypted Order
            </span>
          )}
        </button>
      </div>

      {/* Divider */}
      <div className="h-px bg-[#2A2A2A] my-6"></div>

      {/* Order Book */}
      <div>
        <div className="flex items-center justify-between mb-4">
          <h3 className="text-lg font-semibold text-white flex items-center gap-2">
            <svg className="w-5 h-5 text-[#FFEB3B]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2"/>
            </svg>
            Encrypted Order Book
          </h3>
          <button
            onClick={loadOrders}
            className="text-[#FFEB3B] hover:text-yellow-300 text-sm flex items-center gap-1"
          >
            <svg className="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" d="M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15"/>
            </svg>
            Refresh
          </button>
        </div>

        {orders.length === 0 ? (
          <div className="text-center py-8 text-gray-400">
            <svg className="w-12 h-12 mx-auto mb-3 opacity-50" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" d="M20 13V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7m16 0v5a2 2 0 01-2 2H6a2 2 0 01-2-2v-5m16 0h-2.586a1 1 0 00-.707.293l-2.414 2.414a1 1 0 01-.707.293h-3.172a1 1 0 01-.707-.293l-2.414-2.414A1 1 0 006.586 13H4"/>
            </svg>
            <p>No orders yet. Be the first to place an encrypted order!</p>
          </div>
        ) : (
          <div className="space-y-3">
            {orders.filter(o => o.isActive).map((order) => (
              <div
                key={order.id}
                className={`p-4 rounded-lg border ${
                  order.isBuyOrder 
                    ? 'bg-green-500/5 border-green-500/30' 
                    : 'bg-red-500/5 border-red-500/30'
                }`}
              >
                <div className="flex items-center justify-between mb-2">
                  <span className={`text-sm font-bold ${order.isBuyOrder ? 'text-green-400' : 'text-red-400'}`}>
                    {order.isBuyOrder ? '🟢 BUY' : '🔴 SELL'} #{order.id}
                  </span>
                  <span className="text-xs text-gray-500">
                    {new Date(order.timestamp * 1000).toLocaleString()}
                  </span>
                </div>
                
                <div className="grid grid-cols-2 gap-2 text-sm mb-3">
                  <div>
                    <span className="text-gray-400">Amount:</span>
                    <span className="text-purple-400 ml-2">🔐 Encrypted</span>
                  </div>
                  <div>
                    <span className="text-gray-400">Min Price:</span>
                    <span className="text-white ml-2">{order.minPrice}</span>
                  </div>
                </div>

                <div className="flex gap-2">
                  {userOrders.includes(order.id) && (
                    <>
                      <button
                        onClick={() => decryptOrderAmount(order.id)}
                        disabled={isDecrypting}
                        className="flex-1 py-2 px-3 bg-purple-500/20 text-purple-300 rounded-lg text-sm hover:bg-purple-500/30 transition-all"
                      >
                        🔓 Decrypt Amount
                      </button>
                      <button
                        onClick={() => cancelOrder(order.id)}
                        disabled={isProcessing}
                        className="py-2 px-3 bg-red-500/20 text-red-300 rounded-lg text-sm hover:bg-red-500/30 transition-all"
                      >
                        Cancel
                      </button>
                    </>
                  )}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* How it Works */}
      <div className="mt-8 p-4 bg-[#0A0A0A] border border-[#2A2A2A] rounded-lg">
        <h4 className="text-[#FFEB3B] font-semibold mb-3">🛡️ How MEV Protection Works</h4>
        <div className="space-y-2 text-sm text-gray-400">
          <p>1️⃣ Your order amount is encrypted using Zama's FHE before submission</p>
          <p>2️⃣ MEV bots see the order but cannot read the encrypted amount</p>
          <p>3️⃣ Order matching happens on encrypted data using FHE computations</p>
          <p>4️⃣ Only after execution, amounts are revealed to involved parties</p>
        </div>
      </div>
    </div>
  );
}
