// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {AaveYieldStrategy} from "../src/AaveYieldStrategy.sol";
import {NetflixPaymentProcessorV2} from "../src/NetflixPaymentProcessorV2.sol";
import {MockMetaMaskCard} from "../src/mocks/MockMetaMaskCard.sol";
import {IERC20} from "../src/interfaces/IERC20.sol";
import {IAToken} from "../src/interfaces/IAToken.sol";

contract MetaMaskCardIntegrationTest is Test {
    AaveYieldStrategy public strategy;
    NetflixPaymentProcessorV2 public processor;
    MockMetaMaskCard public metamaskCard;
    
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;
    address constant AUSDC = 0x98C23E9d8f34FEFb1B7BD6a91B7FF122F4e16F5c;
    
    address user = address(0x1);
    address management = address(0x2);
    address donationAddress = address(0x3);
    address cardTreasury = address(0x4);
    
    uint256 constant MONTHLY_PAYMENT = 20e6; // $20 USDC
    uint256 constant DEPOSIT_AMOUNT = 1000e6; // $1000 USDC
    
    IERC20 usdc = IERC20(USDC);
    IAToken aUsdc = IAToken(AUSDC);
    
    function setUp() public {
        // Deploy MetaMask Card mock
        metamaskCard = new MockMetaMaskCard(USDC, cardTreasury);
        
        // Deploy strategy first with temporary donation address
        strategy = new AaveYieldStrategy(
            USDC,
            AUSDC,
            donationAddress, // temporary
            "Netflix Yield Vault",
            "NYV"
        );
        
        // Deploy V2 processor with the strategy
        processor = new NetflixPaymentProcessorV2(
            address(strategy),
            user, // payment recipient
            MONTHLY_PAYMENT,
            address(metamaskCard)
        );
        
        // Link MetaMask Card (processor owner is deployer)
        processor.linkMetaMaskCard("CARD-123-TEST");
        
        // Update strategy's donation address to processor
        vm.prank(address(this)); // deployer is strategy management
        strategy.updateDonationAddress(address(processor));
        
        // Setup: Get USDC for user
        deal(USDC, user, DEPOSIT_AMOUNT);
        
        // User deposits
        vm.startPrank(user);
        usdc.approve(address(strategy), DEPOSIT_AMOUNT);
        strategy.deposit(DEPOSIT_AMOUNT, user);
        vm.stopPrank();
        
        // Initial report to set baseline
        vm.prank(address(this)); // strategy owner (deployer)
        strategy.report();
    }
    
    function testFullIntegrationFlow() public {
        // Simulate yield generation (5% yield to ensure enough for payment)
        deal(USDC, address(strategy), strategy.totalAssets() + 50e6);
        
        // Report profit and mint donation shares (deployer is management)
        (uint256 profit, uint256 loss) = strategy.report();
        
        assertGt(profit, 0, "Should generate profit");
        assertEq(loss, 0, "Should have no loss");
        
        uint256 donationShares = strategy.balanceOf(address(processor));
        assertGt(donationShares, 0, "Processor should receive donation shares");
        
        // Fast forward 30 days
        vm.warp(block.timestamp + 30 days);
        
        // Process payment via MetaMask Card
        uint256 cardTreasuryBefore = usdc.balanceOf(cardTreasury);
        
        processor.processMonthlyPayment();
        
        uint256 cardTreasuryAfter = usdc.balanceOf(cardTreasury);
        
        // Verify payment went to card treasury (allow 10 wei rounding)
        assertApproxEqAbs(cardTreasuryAfter - cardTreasuryBefore, MONTHLY_PAYMENT, 10, "Card treasury should receive payment");
        assertEq(processor.totalPaymentsMade(), 1, "Should record one payment");
        
        // Verify user principal is protected (should be at least original deposit)
        uint256 userShares = strategy.balanceOf(user);
        uint256 userAssets = strategy.convertToAssets(userShares);
        assertGe(userAssets, DEPOSIT_AMOUNT, "User principal should be protected");
        // User gets proportional yield since they hold majority shares (95% of total)
        // With 50M USDC yield added, user should get ~47.5M of it
        assertLe(userAssets, DEPOSIT_AMOUNT + 500e6, "User assets should be reasonable");
    }
    
    function testMultiplePayments() public {
        // Generate yield and make 3 monthly payments
        for (uint256 i = 0; i < 3; i++) {
            // Generate 5% yield (enough for $20 payment)
            deal(USDC, address(strategy), strategy.totalAssets() + 50e6);
            
            strategy.report();
            
            vm.warp(block.timestamp + 30 days);
            
            processor.processMonthlyPayment();
        }
        
        assertEq(processor.totalPaymentsMade(), 3, "Should complete 3 payments");
        
        // Verify total paid to card (allow 30 wei rounding for 3 payments)
        uint256 totalPaid = usdc.balanceOf(cardTreasury);
        assertApproxEqAbs(totalPaid, MONTHLY_PAYMENT * 3, 30, "Should pay at least 3 months");
    }
    
    function testCannotPayWithoutLinkedCard() public {
        // Deploy new strategy
        AaveYieldStrategy newStrategy = new AaveYieldStrategy(
            USDC,
            AUSDC,
            donationAddress, // temporary
            "Test Vault",
            "TV"
        );
        
        // Deploy processor WITHOUT linking card
        NetflixPaymentProcessorV2 unlinkedProcessor = new NetflixPaymentProcessorV2(
            address(newStrategy),
            user,
            MONTHLY_PAYMENT,
            address(metamaskCard)
        );
        // Note: NOT calling linkMetaMaskCard()
        
        // Update strategy's donation address
        newStrategy.updateDonationAddress(address(unlinkedProcessor));
        
        // Deposit
        deal(USDC, user, DEPOSIT_AMOUNT);
        vm.startPrank(user);
        usdc.approve(address(newStrategy), DEPOSIT_AMOUNT);
        newStrategy.deposit(DEPOSIT_AMOUNT, user);
        vm.stopPrank();
        
        // Initial report
        newStrategy.report();
        
        // Generate yield
        deal(USDC, address(newStrategy), newStrategy.totalAssets() + 5e6);
        
        newStrategy.report();
        
        vm.warp(block.timestamp + 30 days);
        
        // Should fail without linked card
        vm.expectRevert("MetaMask Card not linked");
        unlinkedProcessor.processMonthlyPayment();
    }
    
    function testCannotPayWithInsufficientYield() public {
        // Don't generate any yield
        vm.warp(block.timestamp + 30 days);
        
        // Should fail with no donation shares
        vm.expectRevert("No donation shares available");
        processor.processMonthlyPayment();
    }
    
    function testConversionRates() public {
        // Test USD conversion
        uint256 usdRate = metamaskCard.getConversionRate("USD");
        assertEq(usdRate, 1e18, "USD rate should be 1:1");
        
        // Test EUR conversion
        uint256 eurRate = metamaskCard.getConversionRate("EUR");
        assertEq(eurRate, 0.92e18, "EUR rate should be 0.92");
        
        // Test INR conversion
        uint256 inrRate = metamaskCard.getConversionRate("INR");
        assertEq(inrRate, 83.12e18, "INR rate should be 83.12");
    }
}
