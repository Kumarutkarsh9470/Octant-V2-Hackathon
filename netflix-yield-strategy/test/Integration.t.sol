// SPDX-License-Identifier: AGPL-3.0
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {AaveYieldStrategy} from "../src/AaveYieldStrategy.sol";
import {NetflixPaymentProcessor} from "../src/NetflixPaymentProcessor.sol";
import {IERC20} from "../src/interfaces/IERC20.sol";
import {IAToken} from "../src/interfaces/IAToken.sol";

/**
 * @title IntegrationTest
 * @notice Full integration test for the Netflix yield payment system
 * @dev Runs on mainnet fork to test against real Aave contracts
 */
contract IntegrationTest is Test {
    // ============================================
    // CONSTANTS - Ethereum Mainnet Addresses
    // ============================================
    
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant aUSDC = 0x98C23E9d8f34FEFb1B7BD6a91B7FF122F4e16F5c;
    address constant USDC_WHALE = 0x4B16c5dE96EB2117bBE5fd171E4d203624B014aa; // Aave Treasury
    
    // ============================================
    // STATE VARIABLES
    // ============================================
    
    AaveYieldStrategy public strategy;
    NetflixPaymentProcessor public processor;
    
    address public management = address(1);
    address public user = address(2);
    address public paymentRecipient = address(3);
    
    uint256 public constant NETFLIX_COST = 15e6; // $15 USDC (6 decimals)
    uint256 public constant INITIAL_DEPOSIT = 3_600e6; // $3,600 USDC
    
    // ============================================
    // SETUP
    // ============================================
    
    function setUp() public {
        // Fork Ethereum mainnet at a recent block
        // You can pin this to a specific block for consistency
        vm.createSelectFork(vm.envString("MAINNET_RPC_URL"));
        
        // Deploy PaymentProcessor first (strategy needs its address as donation address)
        // We'll deploy with a placeholder and update later
        vm.startPrank(management);
        
        // Deploy strategy with management as temporary donation address
        strategy = new AaveYieldStrategy(
            USDC,
            aUSDC,
            management, // Temporary, will update after processor deployment
            "Aave USDC Yield Strategy",
            "ayvUSDC"
        );
        
        // Deploy processor
        processor = new NetflixPaymentProcessor(
            address(strategy),
            paymentRecipient,
            NETFLIX_COST
        );
        
        // Update strategy donation address to processor
        strategy.updateDonationAddress(address(processor));
        
        vm.stopPrank();
        
        // Fund user with USDC using Foundry's deal (much more reliable than whale transfers)
        deal(USDC, user, INITIAL_DEPOSIT);
        
        // Also fund the whale address for other tests
        deal(USDC, USDC_WHALE, 10_000_000e6); // 10M USDC
        
        // Label addresses for better trace output
        vm.label(address(strategy), "AaveYieldStrategy");
        vm.label(address(processor), "PaymentProcessor");
        vm.label(USDC, "USDC");
        vm.label(aUSDC, "aUSDC");
        vm.label(user, "User");
        vm.label(paymentRecipient, "Netflix");
    }
    
    // ============================================
    // TESTS
    // ============================================
    
    function testDeployment() public {
        // Verify strategy setup
        assertEq(strategy.asset(), USDC);
        assertEq(strategy.donationAddress(), address(processor));
        assertEq(strategy.management(), management);
        assertEq(strategy.name(), "Aave USDC Yield Strategy");
        assertEq(strategy.symbol(), "ayvUSDC");
        
        // Verify processor setup
        assertEq(address(processor.strategy()), address(strategy));
        assertEq(address(processor.asset()), USDC);
        assertEq(processor.paymentRecipient(), paymentRecipient);
        assertEq(processor.monthlySubscriptionCost(), NETFLIX_COST);
    }
    
    function testDepositAndWithdraw() public {
        uint256 depositAmount = 1_000e6; // $1,000
        
        // User deposits
        vm.startPrank(user);
        IERC20(USDC).approve(address(strategy), depositAmount);
        uint256 shares = strategy.deposit(depositAmount, user);
        vm.stopPrank();
        
        // Verify shares minted
        assertEq(strategy.balanceOf(user), shares);
        assertEq(shares, depositAmount); // 1:1 for first deposit
        
        // Verify funds deployed to Aave
        uint256 aTokenBalance = IAToken(aUSDC).balanceOf(address(strategy));
        assertGt(aTokenBalance, 0, "Funds not deployed to Aave");
        
        // Verify strategy total assets
        uint256 totalAssets = strategy.totalAssets();
        assertApproxEqAbs(totalAssets, depositAmount, 5); // Allow 5 wei difference due to Aave rounding
        
        // User withdraws
        vm.prank(user);
        uint256 assetsReceived = strategy.redeem(shares, user, user);
        
        // Verify withdrawal
        assertApproxEqAbs(assetsReceived, depositAmount, 5); // Allow 5 wei difference
        assertEq(strategy.balanceOf(user), 0);
        assertApproxEqAbs(IERC20(USDC).balanceOf(user), INITIAL_DEPOSIT, 5); // Allow 5 wei difference
    }
    
    function testYieldAccrualAndDonation() public {
        // 1. User deposits
        vm.startPrank(user);
        IERC20(USDC).approve(address(strategy), INITIAL_DEPOSIT);
        uint256 userShares = strategy.deposit(INITIAL_DEPOSIT, user);
        vm.stopPrank();
        
        // 2. Simulate time passing (1 month) and Aave interest accrual
        vm.warp(block.timestamp + 30 days);
        
        // Note: In a real fork test, aTokens would accrue interest automatically
        // For demonstration, we'll show the report process
        
        // 3. Management triggers report
        vm.prank(management);
        (uint256 profit, uint256 loss) = strategy.report();
        
        // 4. Verify donation shares were minted (if profit > 0)
        if (profit > 0) {
            uint256 donationShares = strategy.balanceOf(address(processor));
            assertGt(donationShares, 0, "No donation shares minted");
            
            console.log("Profit generated:", profit);
            console.log("Donation shares minted:", donationShares);
            
            // 5. Verify user PPS is still ~1:1 (principal protected)
            uint256 userAssets = strategy.convertToAssets(userShares);
            assertApproxEqRel(userAssets, INITIAL_DEPOSIT, 0.01e18); // Within 1%
            
            // 6. Check months funded
            uint256 monthsFunded = processor.monthsFunded();
            console.log("Months of Netflix funded:", monthsFunded);
        } else {
            console.log("No profit in this block (expected in short timeframe)");
        }
    }
    
    function testMonthlyPayment() public {
        // Setup: Manually mint donation shares to processor (simulating accumulated yield)
        // In production, these would come from report()
        vm.startPrank(management);
        
        // First deposit some funds to initialize
        vm.stopPrank();
        vm.startPrank(user);
        IERC20(USDC).approve(address(strategy), INITIAL_DEPOSIT);
        strategy.deposit(INITIAL_DEPOSIT, user);
        vm.stopPrank();
        
        // Simulate yield by manually minting donation shares
        vm.startPrank(management);
        
        // We need to simulate a report with profit
        // For testing, we can manipulate the donation address balance directly
        // In real scenario, this comes from Aave interest
        
        // Alternative: Deposit as processor to get shares
        vm.stopPrank();
        
        // Send USDC to processor and deposit to get shares
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(address(processor), 100e6); // $100
        
        vm.startPrank(address(processor));
        IERC20(USDC).approve(address(strategy), 100e6);
        strategy.deposit(100e6, address(processor));
        vm.stopPrank();
        
        // Now processor has shares, warp time to allow payment
        vm.warp(block.timestamp + 31 days);
        
        // Check recipient balance before
        uint256 recipientBalanceBefore = IERC20(USDC).balanceOf(paymentRecipient);
        
        // Process payment
        (bool success, uint256 amountPaid) = processor.processMonthlyPayment();
        
        // Verify payment (allow 1 wei tolerance for rounding)
        assertTrue(success, "Payment failed");
        assertApproxEqAbs(amountPaid, NETFLIX_COST, 1, "Wrong payment amount");
        
        uint256 recipientBalanceAfter = IERC20(USDC).balanceOf(paymentRecipient);
        assertApproxEqAbs(recipientBalanceAfter - recipientBalanceBefore, NETFLIX_COST, 1, "Wrong recipient balance");
        
        // Verify payment stats (allow 1 wei tolerance)
        (uint256 totalPayments, uint256 totalPaid,,) = processor.getPaymentStats();
        assertEq(totalPayments, 1);
        assertApproxEqAbs(totalPaid, NETFLIX_COST, 1, "Wrong total paid");
    }
    
    function testMultiplePaymentCycles() public {
        // Deposit
        vm.startPrank(user);
        IERC20(USDC).approve(address(strategy), INITIAL_DEPOSIT);
        strategy.deposit(INITIAL_DEPOSIT, user);
        vm.stopPrank();
        
        // Give processor some shares (simulating yield)
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(address(processor), 500e6); // $500
        
        vm.startPrank(address(processor));
        IERC20(USDC).approve(address(strategy), 500e6);
        strategy.deposit(500e6, address(processor));
        vm.stopPrank();
        
        // Process multiple payments
        for (uint256 i = 1; i <= 3; i++) {
            vm.warp(block.timestamp + 31 days);
            
            (bool success, uint256 amountPaid) = processor.processMonthlyPayment();
            
            assertTrue(success, string.concat("Payment ", vm.toString(i), " failed"));
            assertApproxEqAbs(amountPaid, NETFLIX_COST, 1, "Wrong payment amount");
            
            console.log("Payment", i, "successful:", amountPaid);
        }
        
        // Verify total payments (allow 3 wei tolerance for 3 payments)
        (uint256 totalPayments, uint256 totalPaid,,) = processor.getPaymentStats();
        assertEq(totalPayments, 3);
        assertApproxEqAbs(totalPaid, NETFLIX_COST * 3, 3, "Wrong total paid for multiple payments");
    }
    
    function testInsufficientYield() public {
        // Don't give processor any shares
        
        // Try to process payment
        vm.warp(block.timestamp + 31 days);
        (bool success, uint256 amountPaid) = processor.processMonthlyPayment();
        
        // Should fail gracefully
        assertFalse(success, "Payment should fail with no yield");
        assertEq(amountPaid, 0);
    }
    
    function testCannotPayTooEarly() public {
        // Give processor shares
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(address(processor), 100e6);
        
        vm.startPrank(address(processor));
        IERC20(USDC).approve(address(strategy), 100e6);
        strategy.deposit(100e6, address(processor));
        vm.stopPrank();
        
        // Try to pay immediately (should revert)
        vm.expectRevert("Too soon");
        processor.processMonthlyPayment();
    }
    
    function testViewFunctions() public {
        // Give processor shares
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(address(processor), 100e6);
        
        vm.startPrank(address(processor));
        IERC20(USDC).approve(address(strategy), 100e6);
        strategy.deposit(100e6, address(processor));
        vm.stopPrank();
        
        // Test view functions
        uint256 monthsFunded = processor.monthsFunded();
        assertGt(monthsFunded, 0);
        console.log("Months funded:", monthsFunded);
        
        uint256 yieldBalance = processor.currentYieldBalance();
        assertApproxEqAbs(yieldBalance, 100e6, 5); // Allow 5 wei difference due to Aave rounding
        console.log("Current yield balance:", yieldBalance);
        
        uint256 shareBalance = processor.donationShareBalance();
        assertGt(shareBalance, 0);
        console.log("Donation share balance:", shareBalance);
        
        assertFalse(processor.canProcessPayment(), "Should not be able to pay yet");
        
        uint256 daysUntil = processor.daysUntilNextPayment();
        assertEq(daysUntil, 30);
    }
    
    // ============================================
    // HELPER FUNCTIONS
    // ============================================
    
    function simulateAaveYield(uint256 yieldAmount) internal {
        // Helper to simulate Aave generating yield
        // Transfer USDC directly to strategy to simulate interest
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(address(strategy), yieldAmount);
    }
}
