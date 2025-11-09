// SPDX-License-Identifier: AGPL-3.0
pragma solidity ^0.8.20;

import {IERC20} from "./interfaces/IERC20.sol";
import {IERC4626} from "./interfaces/IERC4626.sol";

/**
 * @title NetflixPaymentProcessor
 * @author Netflix Yield Strategy Team
 * @notice Receives donation shares from Octant YDS vault and redeems them for Netflix subscription payments
 * @dev Acts as the "donation address" in the Octant pattern, but instead of donating to public goods,
 *      it redeems yield for personal subscription payments every 30 days
 *      Implements time-locks to prevent spam and ensure regular monthly payments
 *      Compatible with Chainlink Automation for fully autonomous operation
 */
contract NetflixPaymentProcessor {
    // ============================================
    // STATE VARIABLES
    // ============================================
    
    /// @notice Reference to the ERC-4626 vault (AaveYieldStrategy)
    IERC4626 public immutable strategy;
    
    /// @notice Reference to the underlying asset (USDC)
    IERC20 public immutable asset;
    
    /// @notice Address authorized to update settings
    address public owner;
    
    /// @notice Address that receives the monthly payment (user's wallet for MetaMask Card)
    address public paymentRecipient;
    
    uint256 public monthlySubscriptionCost;
    uint256 public lastPaymentTimestamp;
    uint256 public constant MONTH_SECONDS = 30 days;
    
    uint256 public totalPaymentsMade;
    uint256 public totalAmountPaid;
    
    // ============================================
    // EVENTS
    // ============================================
    
    event PaymentProcessed(
        uint256 indexed paymentNumber,
        uint256 amount,
        uint256 timestamp,
        address recipient
    );
    event SubscriptionCostUpdated(uint256 oldCost, uint256 newCost);
    event RecipientUpdated(address indexed oldRecipient, address indexed newRecipient);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event InsufficientYield(uint256 available, uint256 required, uint256 timestamp);
    
    // ============================================
    // MODIFIERS
    // ============================================
    
    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner");
        _;
    }
    
    // ============================================
    // CONSTRUCTOR
    // ============================================
    
    constructor(
        address _strategy,
        address _paymentRecipient,
        uint256 _monthlyCost
    ) {
        require(_strategy != address(0), "Invalid strategy");
        require(_paymentRecipient != address(0), "Invalid recipient");
        require(_monthlyCost > 0, "Invalid cost");
        
        strategy = IERC4626(_strategy);
        asset = IERC20(strategy.asset());
        paymentRecipient = _paymentRecipient;
        monthlySubscriptionCost = _monthlyCost;
        owner = msg.sender;
        
        lastPaymentTimestamp = block.timestamp;
    }
    
    // ============================================
    // MAIN PAYMENT LOGIC
    // ============================================
    
    /**
     * @notice Process monthly subscription payment
     * @dev Redeems donation shares and sends USDC to payment recipient
     * @return success Whether payment was successful
     * @return amountPaid Amount of USDC sent (0 if insufficient yield)
     */
    function processMonthlyPayment() external virtual returns (bool success, uint256 amountPaid) {
        require(block.timestamp >= lastPaymentTimestamp + MONTH_SECONDS, "Too soon");
        
        // Check donation share balance
        uint256 donationShares = strategy.balanceOf(address(this));
        
        if (donationShares == 0) {
            emit InsufficientYield(0, monthlySubscriptionCost, block.timestamp);
            // Still update timestamp to avoid repeated failures
            lastPaymentTimestamp = block.timestamp;
            return (false, 0);
        }
        
        // Check how much USDC these shares are worth
        uint256 availableAssets = strategy.convertToAssets(donationShares);
        
        if (availableAssets < monthlySubscriptionCost) {
            emit InsufficientYield(availableAssets, monthlySubscriptionCost, block.timestamp);
            // Still update timestamp
            lastPaymentTimestamp = block.timestamp;
            return (false, 0);
        }
        
        // Redeem shares for exactly the monthly cost (or all shares if less)
        uint256 sharesToRedeem = strategy.convertToShares(monthlySubscriptionCost);
        if (sharesToRedeem > donationShares) {
            sharesToRedeem = donationShares;
        }
        
        // Redeem shares → USDC
        uint256 assetsReceived = strategy.redeem(
            sharesToRedeem,
            address(this),
            address(this)
        );
        
        // Send payment to recipient
        uint256 paymentAmount = assetsReceived >= monthlySubscriptionCost 
            ? monthlySubscriptionCost 
            : assetsReceived;
            
        asset.transfer(paymentRecipient, paymentAmount);
        
        // Update counters
        totalPaymentsMade++;
        totalAmountPaid += paymentAmount;
        lastPaymentTimestamp = block.timestamp;
        
        emit PaymentProcessed(totalPaymentsMade, paymentAmount, block.timestamp, paymentRecipient);
        
        return (true, paymentAmount);
    }
    
    /**
     * @notice Emergency function to redeem all donation shares
     * @dev Only owner can call this (e.g., to migrate to new contract)
     */
    function redeemAllShares() external onlyOwner returns (uint256 assetsReceived) {
        uint256 donationShares = strategy.balanceOf(address(this));
        require(donationShares > 0, "No shares to redeem");
        
        assetsReceived = strategy.redeem(
            donationShares,
            owner,
            address(this)
        );
    }
    
    // ============================================
    // VIEW FUNCTIONS
    // ============================================
    
    /**
     * @notice Check if payment can be processed
     */
    function canProcessPayment() public view returns (bool) {
        if (block.timestamp < lastPaymentTimestamp + MONTH_SECONDS) {
            return false;
        }
        
        uint256 donationShares = strategy.balanceOf(address(this));
        if (donationShares == 0) {
            return false;
        }
        
        uint256 availableAssets = strategy.convertToAssets(donationShares);
        return availableAssets >= monthlySubscriptionCost;
    }
    
    /**
     * @notice Calculate how many months of subscription are currently funded
     */
    function monthsFunded() external view returns (uint256) {
        uint256 donationShares = strategy.balanceOf(address(this));
        if (donationShares == 0) return 0;
        
        uint256 availableAssets = strategy.convertToAssets(donationShares);
        return availableAssets / monthlySubscriptionCost;
    }
    
    /**
     * @notice Get current yield balance in USDC
     */
    function currentYieldBalance() external view returns (uint256) {
        uint256 donationShares = strategy.balanceOf(address(this));
        return strategy.convertToAssets(donationShares);
    }
    
    /**
     * @notice Get donation share balance
     */
    function donationShareBalance() external view returns (uint256) {
        return strategy.balanceOf(address(this));
    }
    
    /**
     * @notice Days until next payment can be processed
     */
    function daysUntilNextPayment() external view returns (uint256) {
        uint256 nextPaymentTime = lastPaymentTimestamp + MONTH_SECONDS;
        if (block.timestamp >= nextPaymentTime) {
            return 0;
        }
        return (nextPaymentTime - block.timestamp) / 1 days;
    }
    
    /**
     * @notice Get payment statistics
     */
    function getPaymentStats() external view returns (
        uint256 payments,
        uint256 totalPaid,
        uint256 lastPayment,
        uint256 nextPayment
    ) {
        return (
            totalPaymentsMade,
            totalAmountPaid,
            lastPaymentTimestamp,
            lastPaymentTimestamp + MONTH_SECONDS
        );
    }
    
    // ============================================
    // ADMIN FUNCTIONS
    // ============================================
    
    /**
     * @notice Update monthly subscription cost
     */
    function updateSubscriptionCost(uint256 newCost) external onlyOwner {
        require(newCost > 0, "Invalid cost");
        emit SubscriptionCostUpdated(monthlySubscriptionCost, newCost);
        monthlySubscriptionCost = newCost;
    }
    
    /**
     * @notice Update payment recipient address
     */
    function updatePaymentRecipient(address newRecipient) external onlyOwner {
        require(newRecipient != address(0), "Invalid recipient");
        emit RecipientUpdated(paymentRecipient, newRecipient);
        paymentRecipient = newRecipient;
    }
    
    /**
     * @notice Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Invalid owner");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
    
    /**
     * @notice Manually trigger payment (bypass time check for testing)
     */
    function forcePayment() external onlyOwner returns (bool success, uint256 amountPaid) {
        // Temporarily override time check
        uint256 originalTimestamp = lastPaymentTimestamp;
        lastPaymentTimestamp = block.timestamp - MONTH_SECONDS;
        
        (success, amountPaid) = this.processMonthlyPayment();
        
        // Restore if payment failed
        if (!success) {
            lastPaymentTimestamp = originalTimestamp;
        }
    }
}
