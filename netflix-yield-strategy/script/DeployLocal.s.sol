// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "forge-std/Test.sol";
import "../src/AaveYieldStrategy.sol";
import "../src/NetflixPaymentProcessor.sol";
import "../src/interfaces/IERC20.sol";

contract DeployLocal is Script, Test {
    // Mainnet addresses (for fork)
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;
    address constant A_USDC = 0x98C23E9d8f34FEFb1B7BD6a91B7FF122F4e16F5c;

    function run() external {
        // Get deployer from environment or use default anvil account
        uint256 deployerPrivateKey = vm.envOr("PRIVATE_KEY", uint256(0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80));
        address deployer = vm.addr(deployerPrivateKey);
        
        console.log("Deploying contracts to local fork...");
        console.log("Deployer address:", deployer);
        console.log("Deployer balance:", deployer.balance);

        vm.startBroadcast(deployerPrivateKey);

        // Deploy AaveYieldStrategy first (with deployer as temp donation address)
        AaveYieldStrategy strategy = new AaveYieldStrategy(
            USDC,
            A_USDC,
            deployer, // Temporary donation address, will be updated
            "Netflix Yield Strategy",
            "NYS"
        );
        
        console.log("AaveYieldStrategy deployed at:", address(strategy));

        // Deploy NetflixPaymentProcessor
        NetflixPaymentProcessor processor = new NetflixPaymentProcessor(
            address(strategy),
            deployer, // Payment recipient (can be changed)
            15e6 // 15 USDC monthly cost
        );
        
        console.log("NetflixPaymentProcessor deployed at:", address(processor));

        // Update donation address in strategy to processor
        strategy.updateDonationAddress(address(processor));
        
        console.log("Donation address set to processor");
        console.log("\n=== DEPLOYMENT COMPLETE ===");
        console.log("Strategy:", address(strategy));
        console.log("Processor:", address(processor));
        console.log("Payment Recipient:", deployer);

        vm.stopBroadcast();

        // Fund some test accounts with USDC
        console.log("\n=== FUNDING TEST ACCOUNTS ===");
        
        // Anvil default accounts
        address[5] memory testAccounts = [
            0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266, // Account 0
            0x70997970C51812dc3A010C7d01b50e0d17dc79C8, // Account 1
            0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC, // Account 2
            0x90F79bf6EB2c4f870365E785982E1f101E93b906, // Account 3
            0x15d34AAf54267DB7D7c367839AAf71A00a2C6A65  // Account 4
        ];

        // Use vm.deal to give each account USDC
        for (uint i = 0; i < testAccounts.length; i++) {
            vm.deal(testAccounts[i], 100 ether); // Give ETH for gas
            deal(USDC, testAccounts[i], 10000e6); // Give 10,000 USDC
            console.log("Funded account", i, ":", testAccounts[i]);
            console.log("  ETH balance:", testAccounts[i].balance / 1e18, "ETH");
            console.log("  USDC balance:", IERC20(USDC).balanceOf(testAccounts[i]) / 1e6, "USDC");
        }

        console.log("\n=== SETUP COMPLETE ===");
        console.log("You can now connect your wallet to http://localhost:8545");
        console.log("Use one of the test accounts above");
    }
}
