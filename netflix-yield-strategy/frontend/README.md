# Netflix Yield Strategy - Frontend

## Quick Start

### 1. Install Dependencies

```bash
cd frontend
npm install
```

### 2. Update Contract Addresses

After deploying your contracts, update the addresses in `src/constants.js`:

```javascript
export const ADDRESSES = {
  1: {
    // Mainnet
    STRATEGY: "0xYourStrategyAddress",
    PROCESSOR: "0xYourProcessorAddress",
    USDC: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
  },
  11155111: {
    // Sepolia
    STRATEGY: "0xYourSepoliaStrategyAddress",
    PROCESSOR: "0xYourSepoliaProcessorAddress",
    USDC: "0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8",
  },
};
```

### 3. Get WalletConnect Project ID

1. Go to https://cloud.walletconnect.com
2. Create a free account
3. Create a new project
4. Copy the Project ID
5. Update `App.jsx` line 16:

```javascript
projectId: 'YOUR_PROJECT_ID_HERE',
```

### 4. Run Development Server

```bash
npm run dev
```

Visit http://localhost:3000

## Features

- 🔐 **Wallet Connection**: Connect with MetaMask, WalletConnect, Coinbase Wallet
- 💰 **Deposit/Withdraw**: Full ERC-4626 vault interface
- 📊 **Real-time Stats**: TVL, yield balance, months funded
- ⚡ **Harvest Yield**: Call `report()` to donate yield
- 🎬 **Process Payments**: Pay Netflix subscription from yield
- 📱 **Responsive Design**: Works on mobile and desktop

## Tech Stack

- **React 18** - UI framework
- **Vite** - Build tool
- **Wagmi** - Ethereum React hooks
- **RainbowKit** - Wallet connection UI
- **TailwindCSS** - Styling
- **Ethers v6** - Ethereum library

## Usage

### For Users:

1. Connect wallet
2. Approve USDC spending
3. Deposit USDC (suggest $3,600 for $15/month yield)
4. Wait for yield to accrue
5. Call "Report & Harvest Yield" to donate yield
6. Process monthly payment when available

### For Demo:

1. Show wallet connection
2. Demonstrate deposit flow
3. Show real-time stats updating
4. Explain the 4-step process
5. Highlight Octant YDS innovation

## Deployment

### Build for Production

```bash
npm run build
```

### Deploy to Vercel/Netlify

```bash
# Vercel
vercel deploy

# Netlify
netlify deploy --prod
```

## Notes

- Frontend connects to mainnet/Sepolia based on wallet network
- All transactions are confirmed before UI updates
- Loading states show during transaction processing
- Error handling for insufficient balance/allowance
