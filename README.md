# Four.Meme Token Launchpad

A decentralized meme token factory with bonding curve presale and automated Uniswap listing.

## Overview

This platform allows users to create and launch meme tokens with a built-in fair launch mechanism. Tokens use a bonding curve for initial price discovery, then automatically list on Uniswap V2 when reaching a market cap threshold.

## Key Features

### 🚀 Token Factory
- Create custom ERC20 tokens with metadata (name, symbol, social links, icon)
- Optional immediate presale participation during creation
- Track all deployed tokens and their creators

### 📈 Bonding Curve Presale
- Constant product formula pricing: `k = x * y`
- Buy/sell tokens before Uniswap listing
- 1% fee on all presale transactions
- Automatic price discovery based on supply/demand

### 💧 Auto Liquidity Launch
- Automatically creates Uniswap V2 pair when market cap reaches ~5.3 ETH
- All remaining tokens + ETH added as liquidity
- LP tokens burned to address(0) for permanent liquidity lock
- Trading opens immediately after listing

### 🔒 Security
- Reentrancy protection on all payable functions
- Safe ETH transfers using `.call{value}()`
- Input validation and custom errors
- Deflationary burn mechanism

## Architecture

```
contracts/
├── core/
│   ├── TokenFactory.sol      # Factory for creating tokens
│   ├── FairLaunch.sol        # Time-based fair launch mechanism
│   ├── LiquidityPool.sol     # Liquidity management
│   └── SaleHandler.sol       # Token sale logic
├── interfaces/               # Contract interfaces
└── mocks/                    # Testing contracts

src/v1/
├── Bag.sol                   # Main factory (creates Token contracts)
└── Token.sol                 # ERC20 with bonding curve + Uniswap integration
```

## Main Contracts

### Bag.sol (Factory)
Creates new tokens with metadata and optional presale purchase.

**Functions:**
- `createBump()` - Create a new token
- `createBumpAndBuy()` - Create token + buy immediately

### Token.sol (ERC20 + Bonding Curve)
Full-featured ERC20 with presale and automated DEX listing.

**Key Functions:**
- `presaleSwapETHForToken()` - Buy tokens during presale
- `presaleSwapTokenForETH()` - Sell tokens during presale
- `mCap()` - Get current market cap
- Calculation functions for exact swaps

**Constants:**
- Total Supply: 1 billion tokens
- Market Cap Threshold: ~5.3 ETH
- Presale Fee: 1% (99% to user)
- Router: Uniswap V2

## How It Works

1. **Create Token**
   - User calls `createBump()` or `createBumpAndBuy()` on Bag factory
   - New Token contract deployed with 1B supply held in contract

2. **Presale Phase**
   - Users buy/sell tokens using bonding curve pricing
   - Price increases as more ETH enters, decreases as ETH exits
   - 1% fee sent to dev wallet

3. **Auto Launch**
   - When contract holds >5.3 ETH, trading opens automatically
   - Uniswap V2 pair created
   - All tokens + ETH added as liquidity
   - LP tokens burned (permanent lock)

4. **Trading Phase**
   - Token tradable on Uniswap V2
   - Presale closed
   - Standard DEX trading

## Technology Stack

- **Solidity**: 0.8.20 / 0.8.21
- **Framework**: Hardhat
- **DEX**: Uniswap V2
- **Standard**: ERC20
- **Network**: EVM-compatible chains

## Installation

```bash
# Install dependencies
npm install
# or
yarn install

# Compile contracts
npx hardhat compile

# Run tests
npx hardhat test
```

## Deployment

Deploy scripts available in `script/` directory:
- `Deploy.s.sol` - Main deployment script
- `Deploy_base.s.sol` - Base deployment
- `test/deploy.js` - JavaScript deployment helper

## Project Structure

- `contracts/core/` - Core protocol contracts
- `contracts/interfaces/` - Contract interfaces
- `contracts/mocks/` - Mock contracts for testing
- `src/v1/` - Version 1 implementation (Bag + Token)
- `script/` - Deployment scripts
- `test/` - Test files

## License

MIT

## Contact

Developer: [@Manokil](https://t.me/Rust0x_726)

---

**⚠️ Disclaimer**: This is experimental DeFi software. Use at your own risk. Always DYOR before investing in any token.

