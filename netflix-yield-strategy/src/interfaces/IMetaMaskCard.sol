// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IMetaMaskCard
 * @notice Interface for MetaMask Card integration
 * @dev Allows crypto payments to be converted to fiat for real-world purchases
 */
interface IMetaMaskCard {
    /**
     * @notice Process a card payment using USDC
     * @param amount The amount in USDC (6 decimals)
     * @param currency The fiat currency code (e.g., "USD", "EUR", "INR")
     * @return success Whether the payment was successful
     */
    function processCardPayment(uint256 amount, string memory currency) external returns (bool success);
    
    /**
     * @notice Link a MetaMask Card to an address
     * @param user The address to link the card to
     * @param cardId The unique card identifier
     */
    function linkCard(address user, string memory cardId) external;
    
    /**
     * @notice Check if an address has a linked card
     * @param user The address to check
     * @return isLinked Whether the address has a linked card
     */
    function hasLinkedCard(address user) external view returns (bool isLinked);
    
    /**
     * @notice Get the current conversion rate for a currency
     * @param currency The fiat currency code
     * @return rate The conversion rate (USDC to fiat, 18 decimals)
     */
    function getConversionRate(string memory currency) external view returns (uint256 rate);
    
    event CardLinked(address indexed user, string cardId);
    event PaymentProcessed(address indexed user, uint256 usdcAmount, string currency, uint256 fiatAmount);
}
