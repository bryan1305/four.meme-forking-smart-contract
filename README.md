# Four.Meme Token Launchpad

Create and launch meme tokens with bonding curve presale and auto Uniswap listing.

## What is This?

A smart contract platform for launching meme tokens with:
- 🚀 **Fair Launch** - Bonding curve pricing for presale
- 💧 **Auto Liquidity** - Automatically lists on Uniswap V2
- 🔒 **Secure** - LP tokens burned, reentrancy protection
- 📊 **1 Billion Supply** - Standard meme token economics

## How It Works

1. **Create Token** → Deploy your meme token with name, symbol, and social links
2. **Presale** → Buy/sell on bonding curve until 5.3 ETH market cap
3. **Auto Launch** → Uniswap pair created, liquidity locked forever
4. **Trade** → Token now tradable on Uniswap V2

## Key Features

- Bonding curve formula: `k = x * y`
- 1% fee on presale trades
- Market cap threshold: ~5.3 ETH
- LP tokens burned to `address(0)`
- Total supply: 1,000,000,000 tokens

## Installation

```bash
npm install
npx hardhat compile
npx hardhat test
```

## Main Contracts

- `Bag.sol` - Token factory
- `Token.sol` - ERC20 with bonding curve + Uniswap integration

## License

MIT

## Contact

Developer: [@Manokil](https://t.me/Rust0x_726)

---

**⚠️ Disclaimer**: This is experimental DeFi software. Use at your own risk. Always DYOR before investing in any token.

