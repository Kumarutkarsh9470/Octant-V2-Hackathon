// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {NetflixPaymentProcessor} from "./NetflixPaymentProcessor.sol";
import {IMetaMaskCard} from "./interfaces/IMetaMaskCard.sol";
import {IERC20} from "./interfaces/IERC20.sol";

/**
 * @title NetflixPaymentProcessorV2
 * @notice Enhanced payment processor with MetaMask Card integration
 * @dev Automatically pays Netflix subscription using MetaMask Card with yield funds
 */
contract NetflixPaymentProcessorV2 is NetflixPaymentProcessor {
    IMetaMaskCard public immutable metamaskCard;
    string public constant PAYMENT_CURRENCY = "USD";
    
    event MetaMaskCardPaymentProcessed(uint256 usdcAmount, uint256 timestamp);
    event CardLinked(address indexed user, string cardId);
    
    /**
     * @notice Initialize the V2 processor with MetaMask Card integration
     * @param _strategy The yield strategy vault address
     * @param _paymentRecipient The address receiving payments (can be MetaMask Card or user)
     * @param _monthlyCost The Netflix subscription amount in USDC (6 decimals)
     * @param _metamaskCard The MetaMask Card contract address
     */
    constructor(
        address _strategy,
        address _paymentRecipient,
        uint256 _monthlyCost,
        address _metamaskCard
    ) NetflixPaymentProcessor(
        _strategy,
        _paymentRecipient,
        _monthlyCost
    ) {
        require(_metamaskCard != address(0), "Invalid MetaMask Card address");
        metamaskCard = IMetaMaskCard(_metamaskCard);
    }
    
    /**
     * @notice Link MetaMask Card to this processor
     * @param cardId The unique card identifier
     * @dev Must be called before processing payments
     */
    function linkMetaMaskCard(string memory cardId) external onlyOwner {
        metamaskCard.linkCard(address(this), cardId);
        emit CardLinked(address(this), cardId);
    }
    
    /**
     * @notice Process monthly Netflix payment via MetaMask Card
     * @dev Redeems donation shares and pays Netflix using MetaMask Card
     */
    function processMonthlyPayment() public override returns (bool success, uint256 amountPaid) {
        require(block.timestamp >= lastPaymentTimestamp + MONTH_SECONDS, "Too soon");
        require(metamaskCard.hasLinkedCard(address(this)), "MetaMask Card not linked");
        
        uint256 donationShares = strategy.balanceOf(address(this));
        require(donationShares > 0, "No donation shares available");
        
        uint256 requiredShares = strategy.convertToShares(monthlySubscriptionCost);
        require(donationShares >= requiredShares, "Insufficient donation shares");
        
        // Redeem shares for USDC
        uint256 usdcReceived = strategy.redeem(
            requiredShares,
            address(this),
            address(this)
        );
        
        // Allow small rounding difference (within 10 wei)
        require(usdcReceived + 10 >= monthlySubscriptionCost, "Insufficient USDC received");
        
        // Approve MetaMask Card to spend USDC
        asset.approve(address(metamaskCard), usdcReceived);
        
        // Process payment through MetaMask Card
        bool paymentSuccess = metamaskCard.processCardPayment(usdcReceived, PAYMENT_CURRENCY);
        require(paymentSuccess, "MetaMask Card payment failed");
        
        lastPaymentTimestamp = block.timestamp;
        totalPaymentsMade++;
        totalAmountPaid += usdcReceived;
        
        emit PaymentProcessed(totalPaymentsMade, usdcReceived, block.timestamp, address(metamaskCard));
        emit MetaMaskCardPaymentProcessed(usdcReceived, block.timestamp);
        
        return (true, usdcReceived);
    }
    
    /**
     * @notice Check if MetaMask Card is linked and ready
     * @return ready Whether the card is ready for payments
     */
    function isCardReady() external view returns (bool ready) {
        return metamaskCard.hasLinkedCard(address(this));
    }
}
