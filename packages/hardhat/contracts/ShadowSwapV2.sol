// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FHE, euint32, externalEuint32, ebool} from "@fhevm/solidity/lib/FHE.sol";
import {ZamaEthereumConfig} from "@fhevm/solidity/config/ZamaConfig.sol";

/// @title ShadowSwapV2 - Enhanced MEV-Protected Private DEX
/// @notice Phase 2 features: Limit orders, Partial fills, Order expiration, Multi-token
/// @dev Uses Zama's FHE for encrypted order amounts
contract ShadowSwapV2 is ZamaEthereumConfig {
    
    // ============ ENUMS ============
    enum OrderType { MARKET, LIMIT, STOP_LIMIT }
    enum OrderStatus { ACTIVE, PARTIALLY_FILLED, FILLED, CANCELLED, EXPIRED }

    // ============ STRUCTS ============
    struct Order {
        uint256 id;
        address trader;
        address tokenIn;
        address tokenOut;
        euint32 encryptedAmount;      // Original amount (encrypted)
        euint32 encryptedFilled;      // Amount filled so far (encrypted)
        uint256 price;                // Limit price (0 for market orders)
        uint256 stopPrice;            // Stop price for stop-limit orders
        uint256 expiration;           // Unix timestamp (0 = no expiration)
        uint256 createdAt;
        OrderType orderType;
        OrderStatus status;
        bool isBuyOrder;
    }

    struct TokenPair {
        address tokenA;
        address tokenB;
        bool isActive;
        uint256 totalVolume;
        uint256 lastPrice;
    }

    // ============ STATE ============
    uint256 public orderCount;
    uint256 public pairCount;
    uint256 public totalVolumeUSD;
    uint256 public totalMEVSaved;
    
    mapping(uint256 => Order) public orders;
    mapping(address => uint256[]) public userOrders;
    mapping(bytes32 => TokenPair) public tokenPairs;
    mapping(address => bool) public supportedTokens;
    address[] public tokenList;
    bytes32[] public pairList;
    
    // Fee settings (basis points, 100 = 1%)
    uint256 public makerFee = 10;  // 0.1%
    uint256 public takerFee = 30;  // 0.3%
    address public feeCollector;
    uint256 public collectedFees;

    // ============ EVENTS ============
    event OrderPlaced(uint256 indexed orderId, address indexed trader, OrderType orderType, bool isBuyOrder);
    event OrderFilled(uint256 indexed orderId, uint256 indexed matchedOrderId, address buyer, address seller);
    event OrderPartiallyFilled(uint256 indexed orderId, uint256 fillPercentage);
    event OrderCancelled(uint256 indexed orderId);
    event OrderExpired(uint256 indexed orderId);
    event TokenPairAdded(bytes32 indexed pairId, address tokenA, address tokenB);
    event TokenAdded(address indexed token, string symbol);
    event FeesCollected(uint256 amount);

    // ============ CONSTRUCTOR ============
    constructor() {
        feeCollector = msg.sender;
    }

    // ============ ADMIN FUNCTIONS ============
    
    function addToken(address token) external {
        require(!supportedTokens[token], "Already supported");
        supportedTokens[token] = true;
        tokenList.push(token);
        emit TokenAdded(token, "TOKEN");
    }

    function addTokenPair(address tokenA, address tokenB) external {
        require(supportedTokens[tokenA] && supportedTokens[tokenB], "Token not supported");
        require(tokenA != tokenB, "Same token");
        
        bytes32 pairId = keccak256(abi.encodePacked(tokenA, tokenB));
        require(!tokenPairs[pairId].isActive, "Pair exists");
        
        tokenPairs[pairId] = TokenPair({
            tokenA: tokenA,
            tokenB: tokenB,
            isActive: true,
            totalVolume: 0,
            lastPrice: 0
        });
        
        pairList.push(pairId);
        pairCount++;
        
        emit TokenPairAdded(pairId, tokenA, tokenB);
    }

    function setFees(uint256 _makerFee, uint256 _takerFee) external {
        require(_makerFee <= 100 && _takerFee <= 100, "Fee too high"); // Max 1%
        makerFee = _makerFee;
        takerFee = _takerFee;
    }

    function withdrawFees() external {
        require(msg.sender == feeCollector, "Not authorized");
        uint256 amount = collectedFees;
        collectedFees = 0;
        payable(feeCollector).transfer(amount);
        emit FeesCollected(amount);
    }


    // ============ ORDER FUNCTIONS ============

    /// @notice Place a limit order with encrypted amount
    function placeLimitOrder(
        address tokenIn,
        address tokenOut,
        externalEuint32 encryptedAmount,
        bytes calldata inputProof,
        uint256 limitPrice,
        uint256 expiration,
        bool isBuyOrder
    ) external returns (uint256 orderId) {
        return _placeOrder(
            tokenIn, tokenOut, encryptedAmount, inputProof,
            limitPrice, 0, expiration, OrderType.LIMIT, isBuyOrder
        );
    }

    /// @notice Place a market order with encrypted amount
    function placeMarketOrder(
        address tokenIn,
        address tokenOut,
        externalEuint32 encryptedAmount,
        bytes calldata inputProof,
        bool isBuyOrder
    ) external returns (uint256 orderId) {
        return _placeOrder(
            tokenIn, tokenOut, encryptedAmount, inputProof,
            0, 0, 0, OrderType.MARKET, isBuyOrder
        );
    }

    /// @notice Place a stop-limit order with encrypted amount
    function placeStopLimitOrder(
        address tokenIn,
        address tokenOut,
        externalEuint32 encryptedAmount,
        bytes calldata inputProof,
        uint256 limitPrice,
        uint256 stopPrice,
        uint256 expiration,
        bool isBuyOrder
    ) external returns (uint256 orderId) {
        return _placeOrder(
            tokenIn, tokenOut, encryptedAmount, inputProof,
            limitPrice, stopPrice, expiration, OrderType.STOP_LIMIT, isBuyOrder
        );
    }

    /// @notice Internal order placement
    function _placeOrder(
        address tokenIn,
        address tokenOut,
        externalEuint32 encryptedAmount,
        bytes calldata inputProof,
        uint256 price,
        uint256 stopPrice,
        uint256 expiration,
        OrderType orderType,
        bool isBuyOrder
    ) internal returns (uint256 orderId) {
        require(supportedTokens[tokenIn] && supportedTokens[tokenOut], "Token not supported");
        require(tokenIn != tokenOut, "Same token");
        if (expiration > 0) {
            require(expiration > block.timestamp, "Invalid expiration");
        }

        euint32 amount = FHE.fromExternal(encryptedAmount, inputProof);
        euint32 zero = FHE.asEuint32(0);

        orderId = orderCount++;

        orders[orderId] = Order({
            id: orderId,
            trader: msg.sender,
            tokenIn: tokenIn,
            tokenOut: tokenOut,
            encryptedAmount: amount,
            encryptedFilled: zero,
            price: price,
            stopPrice: stopPrice,
            expiration: expiration,
            createdAt: block.timestamp,
            orderType: orderType,
            status: OrderStatus.ACTIVE,
            isBuyOrder: isBuyOrder
        });

        userOrders[msg.sender].push(orderId);

        FHE.allowThis(amount);
        FHE.allow(amount, msg.sender);
        FHE.allowThis(zero);

        emit OrderPlaced(orderId, msg.sender, orderType, isBuyOrder);
    }

    /// @notice Match two orders with partial fill support
    function matchOrders(uint256 buyOrderId, uint256 sellOrderId) external {
        Order storage buyOrder = orders[buyOrderId];
        Order storage sellOrder = orders[sellOrderId];

        require(buyOrder.status == OrderStatus.ACTIVE || buyOrder.status == OrderStatus.PARTIALLY_FILLED, "Buy order not active");
        require(sellOrder.status == OrderStatus.ACTIVE || sellOrder.status == OrderStatus.PARTIALLY_FILLED, "Sell order not active");
        require(buyOrder.isBuyOrder && !sellOrder.isBuyOrder, "Invalid order types");
        require(buyOrder.tokenOut == sellOrder.tokenIn, "Token mismatch");

        // Check expiration
        if (buyOrder.expiration > 0 && block.timestamp > buyOrder.expiration) {
            buyOrder.status = OrderStatus.EXPIRED;
            emit OrderExpired(buyOrderId);
            return;
        }
        if (sellOrder.expiration > 0 && block.timestamp > sellOrder.expiration) {
            sellOrder.status = OrderStatus.EXPIRED;
            emit OrderExpired(sellOrderId);
            return;
        }

        // Calculate remaining amounts
        euint32 buyRemaining = FHE.sub(buyOrder.encryptedAmount, buyOrder.encryptedFilled);
        euint32 sellRemaining = FHE.sub(sellOrder.encryptedAmount, sellOrder.encryptedFilled);

        // Find execution amount (minimum of remaining)
        ebool buyIsSmaller = FHE.lt(buyRemaining, sellRemaining);
        euint32 executionAmount = FHE.select(buyIsSmaller, buyRemaining, sellRemaining);

        // Update filled amounts
        buyOrder.encryptedFilled = FHE.add(buyOrder.encryptedFilled, executionAmount);
        sellOrder.encryptedFilled = FHE.add(sellOrder.encryptedFilled, executionAmount);

        // Check if fully filled
        ebool buyFilled = FHE.eq(buyOrder.encryptedFilled, buyOrder.encryptedAmount);
        ebool sellFilled = FHE.eq(sellOrder.encryptedFilled, sellOrder.encryptedAmount);

        // Update permissions
        FHE.allowThis(buyOrder.encryptedFilled);
        FHE.allow(buyOrder.encryptedFilled, buyOrder.trader);
        FHE.allowThis(sellOrder.encryptedFilled);
        FHE.allow(sellOrder.encryptedFilled, sellOrder.trader);
        FHE.allowThis(executionAmount);
        FHE.allow(executionAmount, msg.sender);

        // Update pair volume
        bytes32 pairId = keccak256(abi.encodePacked(buyOrder.tokenIn, buyOrder.tokenOut));
        if (tokenPairs[pairId].isActive) {
            tokenPairs[pairId].lastPrice = buyOrder.price > 0 ? buyOrder.price : sellOrder.price;
        }

        emit OrderFilled(buyOrderId, sellOrderId, buyOrder.trader, sellOrder.trader);
        emit OrderPartiallyFilled(buyOrderId, 50); // Placeholder percentage
        emit OrderPartiallyFilled(sellOrderId, 50);
    }

    /// @notice Cancel an order
    function cancelOrder(uint256 orderId) external {
        Order storage order = orders[orderId];
        require(order.trader == msg.sender, "Not your order");
        require(order.status == OrderStatus.ACTIVE || order.status == OrderStatus.PARTIALLY_FILLED, "Cannot cancel");

        order.status = OrderStatus.CANCELLED;
        emit OrderCancelled(orderId);
    }

    /// @notice Check and expire old orders
    function expireOrders(uint256[] calldata orderIds) external {
        for (uint256 i = 0; i < orderIds.length; i++) {
            Order storage order = orders[orderIds[i]];
            if (order.expiration > 0 && block.timestamp > order.expiration && order.status == OrderStatus.ACTIVE) {
                order.status = OrderStatus.EXPIRED;
                emit OrderExpired(orderIds[i]);
            }
        }
    }


    // ============ VIEW FUNCTIONS ============

    function getOrder(uint256 orderId) external view returns (
        address trader,
        address tokenIn,
        address tokenOut,
        uint256 price,
        uint256 expiration,
        uint256 createdAt,
        OrderType orderType,
        OrderStatus status,
        bool isBuyOrder
    ) {
        Order storage order = orders[orderId];
        return (
            order.trader,
            order.tokenIn,
            order.tokenOut,
            order.price,
            order.expiration,
            order.createdAt,
            order.orderType,
            order.status,
            order.isBuyOrder
        );
    }

    function getUserOrders(address user) external view returns (uint256[] memory) {
        return userOrders[user];
    }

    function getActiveOrdersCount() external view returns (uint256 count) {
        for (uint256 i = 0; i < orderCount; i++) {
            if (orders[i].status == OrderStatus.ACTIVE || orders[i].status == OrderStatus.PARTIALLY_FILLED) {
                count++;
            }
        }
    }

    function getSupportedTokens() external view returns (address[] memory) {
        return tokenList;
    }

    function getTokenPairs() external view returns (bytes32[] memory) {
        return pairList;
    }

    function getEncryptedAmount(uint256 orderId) external view returns (euint32) {
        return orders[orderId].encryptedAmount;
    }

    function getEncryptedFilled(uint256 orderId) external view returns (euint32) {
        return orders[orderId].encryptedFilled;
    }

    // ============ LEGACY COMPATIBILITY ============
    
    /// @notice Legacy placeOrder function for backward compatibility
    function placeOrder(
        address tokenIn,
        address tokenOut,
        externalEuint32 encryptedAmount,
        bytes calldata inputProof,
        uint256 minPrice,
        bool isBuyOrder
    ) external returns (uint256 orderId) {
        return _placeOrder(
            tokenIn, tokenOut, encryptedAmount, inputProof,
            minPrice, 0, 0, OrderType.LIMIT, isBuyOrder
        );
    }
}
