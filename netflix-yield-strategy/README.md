# Netflix Yield Strategy

Automated Netflix payments using Aave yield

## Overview

Pay for Netflix with DeFi yield instead of your bank account:

- Deposit USDC into Aave (earns around 5% APY)
- Yield automatically goes to paying Netflix subscription
- Your principal stays safe, can withdraw anytime
- Uses Octant v2 donation pattern for yield distribution

### How it works

Instead of paying $15 every month, deposit ~$3600 USDC once. The 5% yield generates about $180/year which covers Netflix. Your $3600 stays yours and you can take it out whenever.

## Architecture

Basic flow:

1. User deposits USDC
2. Strategy puts it in Aave
3. Yield gets turned into donation shares (Octant pattern)
4. Processor redeems shares monthly for Netflix payment

### Main Contracts

**AaveYieldStrategy.sol** - The vault

- ERC-4626 standard
- Deposits go to Aave V3
- When profit happens, mints donation shares
- If loss happens, burns donation shares (protects your principal)

**NetflixPaymentProcessor.sol** - Payment handler

- Gets the donation shares
- Redeems them every month for USDC
- Sends payment
- Keeps track of history

**NetflixPaymentProcessorV2.sol** - With MetaMask Card

- Same as above but integrates with MetaMask Card
- Automatically converts USDC to fiat for Netflix payment

## 🎨 Frontend Demo

A complete React frontend is included for the hackathon demo!

### Quick Launch

```bash
cd frontend
npm install
npm run dev
# Visit http://localhost:3000
```

See [frontend/SETUP.md](frontend/SETUP.md) for detailed instructions.

### Features

- 🔐 Wallet connection (MetaMask, WalletConnect, Rainbow, Coinbase)
- 💵 Deposit/Withdraw USDC interface
- 📊 Real-time stats (TVL, yield, months funded)
- ⚡ Harvest yield button
- 🎬 Process monthly payment
- 📱 Fully responsive design

## 🚀 Smart Contract Quick Start

### Prerequisites

1. **Install Foundry** (if not already installed):

   ```powershell
   # Windows (using Chocolatey)
   choco install foundry

   # Or manually download from: https://getfoundry.sh/
   ```

2. **Get an RPC URL**:

   - Sign up for free at [Alchemy](https://www.alchemy.com/) or [Infura](https://infura.io/)
   - Create an Ethereum Mainnet project
   - Copy the RPC URL

3. **Create a test wallet**:
   - Use MetaMask or any wallet to create a NEW wallet (don't use your main one!)
   - Copy the private key
   - Fund it with testnet ETH from [Sepolia Faucet](https://sepoliafaucet.com/)

### Setup

1. **Clone and configure**:

   ```powershell
   cd c:\Users\My\Desktop\Defi\netflix-yield-strategy

   # Copy environment template
   copy .env.example .env

   # Edit .env with your values
   notepad .env
   ```

2. **Install dependencies**:

   ```powershell
   forge install
   ```

3. **Run tests** (mainnet fork):
   ```powershell
   forge test --fork-url YOUR_MAINNET_RPC_URL -vv
   ```

## 📝 Usage

### Option 1: Deploy to Sepolia Testnet (Recommended for Demo)

1. **Set environment variables** in `.env`:

   ```env
   SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY
   PRIVATE_KEY=0xYOUR_PRIVATE_KEY
   PAYMENT_RECIPIENT=0xYourWalletAddress
   ETHERSCAN_API_KEY=YOUR_ETHERSCAN_KEY
   ```

2. **Deploy contracts**:

   ```powershell
   forge script script/Deploy.s.sol:Deploy --rpc-url sepolia --broadcast --verify
   ```

3. **Save deployed addresses** (from output):

   ```powershell
   # Add to .env
   STRATEGY_ADDRESS=0x...
   PROCESSOR_ADDRESS=0x...
   ```

4. **Get testnet USDC**:

   - Go to [Aave Sepolia Faucet](https://staging.aave.com/faucet/)
   - Connect wallet and mint USDC

5. **Deposit USDC**:

   ```powershell
   # Approve USDC
   cast send 0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8 "approve(address,uint256)" $STRATEGY_ADDRESS 100000000 --rpc-url sepolia --private-key $PRIVATE_KEY

   # Deposit 100 USDC (100000000 = 100 * 10^6)
   cast send $STRATEGY_ADDRESS "deposit(uint256,address)" 100000000 YOUR_ADDRESS --rpc-url sepolia --private-key $PRIVATE_KEY
   ```

6. **Trigger yield report** (after some time):

   ```powershell
   cast send $STRATEGY_ADDRESS "report()" --rpc-url sepolia --private-key $PRIVATE_KEY
   ```

7. **Process monthly payment** (after 30 days):
   ```powershell
   cast send $PROCESSOR_ADDRESS "processMonthlyPayment()" --rpc-url sepolia --private-key $PRIVATE_KEY
   ```

### Option 2: Local Fork Testing (Instant Results)

```powershell
# Run all tests
forge test --fork-url $MAINNET_RPC_URL -vvv

# Run specific test
forge test --fork-url $MAINNET_RPC_URL --match-test testYieldAccrualAndDonation -vvv
```

## 📊 How to Demo for Hackathon

### Scenario 1: Live Testnet Demo

1. Deploy to Sepolia (5 minutes)
2. Deposit 100 USDC (1 minute)
3. Show Etherscan transactions:
   - Deposit transaction
   - Aave supply transaction
   - Strategy shares minted
4. Explain: "In production, after 30 days of 5% APY yield, we'd have enough to pay Netflix"
5. Manually call `report()` to show donation share minting
6. Call `processMonthlyPayment()` to show payment flow

### Scenario 2: Fork Test Demo (More Impressive)

1. Run test suite with verbose output:

   ```powershell
   forge test --fork-url $MAINNET_RPC_URL --match-contract IntegrationTest -vvv
   ```

2. Show output with:

   - ✅ Deposit successful
   - ✅ Funds deployed to Aave
   - ✅ Yield accrued and donation shares minted
   - ✅ Monthly payment processed
   - ✅ Recipient received exactly $15 USDC

3. Show the code logic in contracts

### Key Talking Points

1. **Problem**: Netflix costs $15/month = $180/year. Most people pay this from income.

2. **Solution**: Deposit $3,600 once. At 5% APY, yield = $180/year. Pay Netflix from yield, keep principal forever.

3. **Innovation**:

   - ERC-4626 standard (composable with all DeFi)
   - Yield Donating Strategy pattern (from Yearn V3)
   - Automated with Chainlink (in production version)
   - Works with any subscription (Spotify, GitHub, etc.)

4. **Security**:

   - Principal is never touched
   - User can withdraw anytime
   - Donation shares buffer protects against losses
   - Aave is battle-tested ($10B+ TVL)

5. **Future**:
   - Add Chainlink Automation for automatic `report()` and `processMonthlyPayment()`
   - Integrate Crypto.com Pay for automatic crypto→fiat conversion
   - Support multiple subscriptions per user
   - Social pooling (friends split deposits and subscriptions)

## 🧪 Testing

### Run All Tests

```powershell
forge test --fork-url $MAINNET_RPC_URL
```

### Run Specific Tests

```powershell
# Test deposit/withdraw
forge test --fork-url $MAINNET_RPC_URL --match-test testDepositAndWithdraw -vv

# Test yield donation
forge test --fork-url $MAINNET_RPC_URL --match-test testYieldAccrualAndDonation -vvv

# Test monthly payment
forge test --fork-url $MAINNET_RPC_URL --match-test testMonthlyPayment -vv
```

### Test Coverage

```powershell
forge coverage --fork-url $MAINNET_RPC_URL
```

## 📈 Economics

### Required Deposit Calculation

For a $15/month subscription:

- Annual cost: $15 × 12 = $180
- At 5% APY: Principal needed = $180 / 0.05 = **$3,600**
- At 4% APY: Principal needed = $180 / 0.04 = **$4,500**

### Multi-Subscription Example

| Subscription | Monthly Cost | Annual Cost | Principal @ 5% APY |
| ------------ | ------------ | ----------- | ------------------ |
| Netflix      | $15          | $180        | $3,600             |
| Spotify      | $10          | $120        | $2,400             |
| GitHub Pro   | $4           | $48         | $960               |
| **Total**    | **$29**      | **$348**    | **$6,960**         |

Deposit $7,000 once → All three subscriptions covered forever!

## 🔧 Advanced Features

### For Developers

**Add health checks** (production):

```solidity
// Modify AaveYieldStrategy.sol to inherit BaseHealthCheck
// Set profit/loss limits to prevent oracle manipulation
```

**Add Chainlink Automation**:

```solidity
// Implement checkUpkeep/performUpkeep in NetflixPaymentProcessor
// Register on automation.chain.link
```

**Integrate Crypto.com Pay**:

```typescript
// Add off-chain listener for PaymentProcessed events
// Trigger Crypto.com Pay API to pay Netflix
```

### Contract Addresses (After Deployment)

**Sepolia Testnet**:

- AaveYieldStrategy: `[TO BE DEPLOYED]`
- NetflixPaymentProcessor: `[TO BE DEPLOYED]`
- USDC (Aave): `0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8`
- aUSDC: `0x16dA4541aD1807f4443d92D26044C1147406EB80`

## 🛠️ Troubleshooting

### "forge: command not found"

- Install Foundry: https://getfoundry.sh/
- Restart your terminal

### "Insufficient allowance"

- Approve USDC first: `cast send USDC_ADDRESS "approve(address,uint256)" STRATEGY_ADDRESS AMOUNT`

### "Too soon" when calling processMonthlyPayment

- Payment can only be called every 30 days
- For testing, use `forcePayment()` (owner only)

### Tests fail with "No profit in this block"

- Aave interest accrues slowly
- Tests show the mechanics; real yield takes time
- For instant results, manually transfer USDC to strategy to simulate yield

## 📚 Resources

- [Octant v2 Documentation](https://docs.octant.app/)
- [Aave V3 Docs](https://docs.aave.com/developers/)
- [ERC-4626 Standard](https://eips.ethereum.org/EIPS/eip-4626)
- [Foundry Book](https://book.getfoundry.sh/)
- [Yearn V3 Tokenized Strategy](https://github.com/yearn/tokenized-strategy)

## 📄 License

AGPL-3.0

## 🙏 Acknowledgments

- Octant v2 team for the YDS framework
- Yearn Finance for the Tokenized Strategy pattern
- Aave for reliable yield generation
- Foundry for excellent dev tools

---

**Built for the Octant Hackathon 2024** 🚀

For questions or issues, please open a GitHub issue or contact the team.
