// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "../interfaces/IERC20.sol";
import {IMetaMaskCard} from "../interfaces/IMetaMaskCard.sol";

/**
 * @title MockMetaMaskCard
 * @notice Mock implementation of MetaMask Card for testing and regions where card is unavailable
 * @dev This simulates the MetaMask Card API for development and testing purposes
 */
contract MockMetaMaskCard is IMetaMaskCard {
    IERC20 public immutable usdc;
    address public immutable treasury;
    
    mapping(address => string) public linkedCards;
    mapping(string => uint256) public conversionRates;
    
    uint256 public totalPaymentsProcessed;
    
    constructor(address _usdc, address _treasury) {
        usdc = IERC20(_usdc);
        treasury = _treasury;
        
        // Initialize conversion rates (18 decimals for precision)
        conversionRates["USD"] = 1e18;        // 1 USDC = 1 USD
        conversionRates["EUR"] = 0.92e18;     // 1 USDC = 0.92 EUR
        conversionRates["INR"] = 83.12e18;    // 1 USDC = 83.12 INR
    }
    
    /**
     * @notice Process a card payment using USDC
     * @param amount The amount in USDC (6 decimals)
     * @param currency The fiat currency code
     * @return success Whether the payment was successful
     */
    function processCardPayment(uint256 amount, string memory currency) 
        external 
        override 
        returns (bool success) 
    {
        require(bytes(linkedCards[msg.sender]).length > 0, "No card linked");
        require(amount > 0, "Amount must be positive");
        
        // Pull USDC from sender
        require(usdc.transferFrom(msg.sender, treasury, amount), "USDC transfer failed");
        
        // Calculate fiat amount
        uint256 rate = conversionRates[currency];
        require(rate > 0, "Unsupported currency");
        
        uint256 fiatAmount = (amount * rate) / 1e18;
        
        totalPaymentsProcessed++;
        
        emit PaymentProcessed(msg.sender, amount, currency, fiatAmount);
        
        return true;
    }
    
    /**
     * @notice Link a MetaMask Card to an address
     * @param user The address to link the card to
     * @param cardId The unique card identifier
     */
    function linkCard(address user, string memory cardId) external override {
        require(user != address(0), "Invalid user");
        require(bytes(cardId).length > 0, "Invalid card ID");
        
        linkedCards[user] = cardId;
        
        emit CardLinked(user, cardId);
    }
    
    /**
     * @notice Check if an address has a linked card
     * @param user The address to check
     * @return isLinked Whether the address has a linked card
     */
    function hasLinkedCard(address user) external view override returns (bool isLinked) {
        return bytes(linkedCards[user]).length > 0;
    }
    
    /**
     * @notice Get the current conversion rate for a currency
     * @param currency The fiat currency code
     * @return rate The conversion rate (USDC to fiat, 18 decimals)
     */
    function getConversionRate(string memory currency) external view override returns (uint256 rate) {
        return conversionRates[currency];
    }
    
    /**
     * @notice Update conversion rate (admin function for testing)
     * @param currency The fiat currency code
     * @param rate The new conversion rate (18 decimals)
     */
    function updateConversionRate(string memory currency, uint256 rate) external {
        conversionRates[currency] = rate;
    }
}
