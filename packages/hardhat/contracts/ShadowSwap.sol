// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FHE, euint32, externalEuint32, ebool} from "@fhevm/solidity/lib/FHE.sol";
import {ZamaEthereumConfig} from "@fhevm/solidity/config/ZamaConfig.sol";

/// @title ShadowSwap - MEV-Protected Private DEX
/// @notice A decentralized exchange with encrypted order book to prevent front-running
/// @dev Uses Zama's FHE to keep order amounts private until execution
contract ShadowSwap is ZamaEthereumConfig {
    
    // Order structure with encrypted amount
    struct Order {
        address trader;
        address tokenIn;
        address tokenOut;
        euint32 encryptedAmount;  // Hidden from MEV bots!
        uint256 minPrice;         // Minimum acceptable price (public for matching)
        uint256 timestamp;
        bool isActive;
        bool isBuyOrder;
    }

    // Order tracking
    uint256 public orderCount;
    mapping(uint256 => Order) public orders;
    mapping(address => uint256[]) public userOrders;
    
    // Supported tokens
    mapping(address => bool) public supportedTokens;
    address[] public tokenList;
    
    // Events
    event OrderPlaced(uint256 indexed orderId, address indexed trader, bool isBuyOrder, address tokenIn, address tokenOut);
    event OrderExecuted(uint256 indexed orderId, address indexed buyer, address indexed seller, uint256 executedAmount);
    event OrderCancelled(uint256 indexed orderId);
    event TokenAdded(address indexed token);

    constructor() {
        // Constructor - tokens will be added separately
    }

    /// @notice Add a supported token
    function addSupportedToken(address token) external {
        require(!supportedTokens[token], "Token already supported");
        supportedTokens[token] = true;
        tokenList.push(token);
        emit TokenAdded(token);
    }

    /// @notice Place an encrypted buy/sell order
    /// @param tokenIn Token to sell
    /// @param tokenOut Token to buy
    /// @param encryptedAmount Encrypted order amount (hidden from everyone!)
    /// @param inputProof Proof for encrypted input
    /// @param minPrice Minimum price willing to accept
    /// @param isBuyOrder True for buy, false for sell
    function placeOrder(
        address tokenIn,
        address tokenOut,
        externalEuint32 encryptedAmount,
        bytes calldata inputProof,
        uint256 minPrice,
        bool isBuyOrder
    ) external returns (uint256 orderId) {
        require(supportedTokens[tokenIn] && supportedTokens[tokenOut], "Token not supported");
        require(tokenIn != tokenOut, "Same token");
        
        // Convert external encrypted input to internal
        euint32 amount = FHE.fromExternal(encryptedAmount, inputProof);
        
        orderId = orderCount++;
        
        orders[orderId] = Order({
            trader: msg.sender,
            tokenIn: tokenIn,
            tokenOut: tokenOut,
            encryptedAmount: amount,
            minPrice: minPrice,
            timestamp: block.timestamp,
            isActive: true,
            isBuyOrder: isBuyOrder
        });
        
        userOrders[msg.sender].push(orderId);
        
        // Allow contract and trader to access encrypted amount
        FHE.allowThis(amount);
        FHE.allow(amount, msg.sender);
        
        emit OrderPlaced(orderId, msg.sender, isBuyOrder, tokenIn, tokenOut);
    }


    /// @notice Match two orders privately using FHE
    /// @dev Matching happens on encrypted data - no one sees amounts until execution
    function matchOrders(uint256 buyOrderId, uint256 sellOrderId) external {
        Order storage buyOrder = orders[buyOrderId];
        Order storage sellOrder = orders[sellOrderId];
        
        require(buyOrder.isActive && sellOrder.isActive, "Order not active");
        require(buyOrder.isBuyOrder && !sellOrder.isBuyOrder, "Invalid order types");
        require(buyOrder.tokenOut == sellOrder.tokenIn, "Token mismatch");
        require(buyOrder.tokenIn == sellOrder.tokenOut, "Token mismatch");
        
        // FHE comparison - find minimum of two encrypted amounts
        // This happens on encrypted data!
        ebool buyIsSmaller = FHE.lt(buyOrder.encryptedAmount, sellOrder.encryptedAmount);
        euint32 executionAmount = FHE.select(buyIsSmaller, buyOrder.encryptedAmount, sellOrder.encryptedAmount);
        
        // Update remaining amounts (still encrypted!)
        buyOrder.encryptedAmount = FHE.sub(buyOrder.encryptedAmount, executionAmount);
        sellOrder.encryptedAmount = FHE.sub(sellOrder.encryptedAmount, executionAmount);
        
        // Allow access to updated amounts
        FHE.allowThis(buyOrder.encryptedAmount);
        FHE.allow(buyOrder.encryptedAmount, buyOrder.trader);
        FHE.allowThis(sellOrder.encryptedAmount);
        FHE.allow(sellOrder.encryptedAmount, sellOrder.trader);
        FHE.allowThis(executionAmount);
        FHE.allow(executionAmount, msg.sender);
        
        // Check if orders are fully filled (encrypted comparison with zero)
        euint32 zero = FHE.asEuint32(0);
        ebool buyFilled = FHE.eq(buyOrder.encryptedAmount, zero);
        ebool sellFilled = FHE.eq(sellOrder.encryptedAmount, zero);
        
        // Note: In production, you'd use FHE.decrypt() callback to update isActive
        // For demo, we keep orders active until manually cancelled
        
        emit OrderExecuted(buyOrderId, buyOrder.trader, sellOrder.trader, 0); // Amount hidden
    }

    /// @notice Cancel an order
    function cancelOrder(uint256 orderId) external {
        Order storage order = orders[orderId];
        require(order.trader == msg.sender, "Not your order");
        require(order.isActive, "Already cancelled");
        
        order.isActive = false;
        emit OrderCancelled(orderId);
    }

    /// @notice Get user's order IDs
    function getUserOrders(address user) external view returns (uint256[] memory) {
        return userOrders[user];
    }

    /// @notice Get order details (amount stays encrypted!)
    function getOrder(uint256 orderId) external view returns (
        address trader,
        address tokenIn,
        address tokenOut,
        uint256 minPrice,
        uint256 timestamp,
        bool isActive,
        bool isBuyOrder
    ) {
        Order storage order = orders[orderId];
        return (
            order.trader,
            order.tokenIn,
            order.tokenOut,
            order.minPrice,
            order.timestamp,
            order.isActive,
            order.isBuyOrder
        );
    }

    /// @notice Get encrypted amount (only accessible by trader)
    function getEncryptedAmount(uint256 orderId) external view returns (euint32) {
        return orders[orderId].encryptedAmount;
    }

    /// @notice Get all supported tokens
    function getSupportedTokens() external view returns (address[] memory) {
        return tokenList;
    }

    /// @notice Get total active orders count
    function getActiveOrdersCount() external view returns (uint256 count) {
        for (uint256 i = 0; i < orderCount; i++) {
            if (orders[i].isActive) count++;
        }
    }
}
