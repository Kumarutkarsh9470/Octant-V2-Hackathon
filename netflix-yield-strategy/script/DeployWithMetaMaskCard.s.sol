// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import {AaveYieldStrategy} from "../src/AaveYieldStrategy.sol";
import {NetflixPaymentProcessorV2} from "../src/NetflixPaymentProcessorV2.sol";
import {MockMetaMaskCard} from "../src/mocks/MockMetaMaskCard.sol";

contract DeployWithMetaMaskCard is Script {
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant AAVE_POOL = 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2;
    
    uint256 constant MONTHLY_PAYMENT = 20e6; // $20 USDC for Netflix
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy MetaMask Card mock (for testing/regions without card)
        MockMetaMaskCard metamaskCard = new MockMetaMaskCard(USDC, deployer);
        console.log("MockMetaMaskCard deployed at:", address(metamaskCard));
        
        // Deploy V2 Processor first (temporary strategy address)
        NetflixPaymentProcessorV2 processor = new NetflixPaymentProcessorV2(
            address(0), // temporary
            deployer, // payment recipient
            MONTHLY_PAYMENT,
            address(metamaskCard)
        );
        console.log("ProcessorV2 (temp) deployed at:", address(processor));
        
        // Deploy Strategy with processor as donation address
        address AUSDC = 0x98C23E9d8f34FEFb1B7BD6a91B7FF122F4e16F5c;
        AaveYieldStrategy strategy = new AaveYieldStrategy(
            USDC,
            AUSDC,
            address(processor),
            "Netflix Yield Vault",
            "NYV"
        );
        console.log("Strategy deployed at:", address(strategy));
        
        // Redeploy processor with correct strategy
        processor = new NetflixPaymentProcessorV2(
            address(strategy),
            deployer,
            MONTHLY_PAYMENT,
            address(metamaskCard)
        );
        console.log("ProcessorV2 (final) deployed at:", address(processor));
        
        // Redeploy strategy with final processor
        strategy = new AaveYieldStrategy(
            USDC,
            AUSDC,
            address(processor),
            "Netflix Yield Vault",
            "NYV"
        );
        console.log("Strategy (final) deployed at:", address(strategy));
        
        // Link MetaMask Card
        processor.linkMetaMaskCard("NETFLIX-CARD-001");
        console.log("MetaMask Card linked");
        
        vm.stopBroadcast();
        
        console.log("\n=== Deployment Complete ===");
        console.log("Strategy:", address(strategy));
        console.log("ProcessorV2:", address(processor));
        console.log("MetaMask Card:", address(metamaskCard));
        console.log("Management:", deployer);
    }
}
