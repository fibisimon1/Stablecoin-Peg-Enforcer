# 🏦 Stablecoin Peg Enforcer

A **decentralized stablecoin protocol** built on Stacks that maintains price stability through collateral management and automated peg enforcement mechanisms. 🎯

## 🌟 Features

- 💰 **Collateralized Stablecoin Minting** - Over-collateralized position management
- 📊 **Price Oracle Integration** - Real-time price feeds for accurate valuations  
- ⚖️ **Automatic Peg Enforcement** - Buy/sell mechanisms to maintain $1.00 peg
- 🔥 **Liquidation System** - Protects protocol from undercollateralized positions
- 🛡️ **Stability Pool** - Community-funded insurance mechanism
- ⏸️ **Emergency Controls** - Circuit breakers for extreme market conditions

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Stacks CLI](https://docs.stacks.co/build-apps/cli) for deployment

### Installation

```bash
git clone <repository-url>
cd stablecoin-peg-enforcer
clarinet check
```

### 🧪 Testing

```bash
clarinet test
```

## 📖 How It Works

### 🏗️ Core Concepts

1. **Collateral Deposit** 💎
   - Users deposit STX as collateral
   - Minimum 150% collateralization ratio required

2. **Stablecoin Minting** 🪙
   - Mint stable tokens against deposited collateral
   - Automatic calculation of maximum mintable amount

3. **Price Stability** ⚖️
   - Oracle-fed price updates
   - Automated arbitrage opportunities when peg breaks

4. **Risk Management** 🛡️
   - Liquidation at 120% collateral ratio
   - Stability fees accrue over time
   - Emergency pause functionality

### 💡 Usage Examples

#### Deposit Collateral & Mint Stablecoins
```clarity
;; Deposit 1000 STX as collateral
(contract-call? .stablecoin-peg-enforcer deposit-collateral u1000000000)

;; Mint 500 stable tokens (assuming 150% ratio)
(contract-call? .stablecoin-peg-enforcer mint-stable u500000000)
```

#### Manage Your Position
```clarity
;; Check your position
(contract-call? .stablecoin-peg-enforcer get-user-position tx-sender)

;; Check collateral ratio
(contract-call? .stablecoin-peg-enforcer get-collateral-ratio tx-sender)

;; Burn tokens to reduce debt
(contract-call? .stablecoin-peg-enforcer burn-stable u100000000)
```

#### Peg Enforcement Trading
```clarity
;; When stable token trades below $1.00 - buy and burn for profit
(contract-call? .stablecoin-peg-enforcer peg-enforcement-buy u100000000)

;; When stable token trades above $1.00 - sell STX for new tokens
(contract-call? .stablecoin-peg-enforcer peg-enforcement-sell u100000000)
```

## 🔧 Contract Functions

### 📝 Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-oracle-price` | Current price from oracle |
| `get-user-position` | User's collateral and debt |
| `get-collateral-ratio` | User's current ratio |
| `is-liquidatable` | Check if position can be liquidated |
| `calculate-max-mint` | Max tokens mintable for collateral |

### ⚡ Public Functions

| Function | Description |
|----------|-------------|
| `deposit-collateral` | Add STX collateral to position |
| `withdraw-collateral` | Remove excess collateral |
| `mint-stable` | Create new stable tokens |
| `burn-stable` | Destroy tokens to reduce debt |
| `liquidate-position` | Liquidate undercollateralized user |
| `peg-enforcement-buy` | Buy tokens below peg |
| `peg-enforcement-sell` | Sell STX above peg |

### 🔐 Admin Functions

| Function | Description |
|----------|-------------|
| `authorize-oracle` | Add authorized price oracle |
| `update-oracle-price` | Update current price (oracle only) |
| `toggle-emergency-pause` | Emergency stop mechanism |

## ⚙️ Configuration

### Key Parameters
- **Peg Price**: `1,000,000` micro-units ($1.00)
- **Min Collateral Ratio**: `150%`
- **Liquidation Threshold**: `120%`
- **Stability Fee**: `5%` annually
- **Max Oracle Age**: `100` blocks

## 🚨 Risk Warnings

- ⚠️ **Smart Contract Risk** - Unaudited code, use at own risk
- 📉 **Liquidation Risk** - Maintain adequate collateral ratios
- 🔄 **Oracle Dependency** - Price accuracy depends on oracle feeds
- 💸 **Stability Fees** - Borrowing costs accrue over time

## 🛠️ Development

### Project Structure
```
├── contracts/
│   └── stablecoin-peg-enforcer.clar    # Main contract
├── tests/                              # Test files
├── settings/                           # Deployment configs
└── Clarinet.toml                      # Project configuration
```

### Contributing
1. Fork the repository 🍴
2. Create feature branch 🌿
3. Write tests ✅
4. Submit pull request 📤

## 📄 License

MIT License - see [LICENSE](LICENSE) file for details.

## 🤝 Community

- 💬 [Discord](https://discord.gg/stacks)
- 🐦 [Twitter](https://twitter.com/Stacks)
- 📚 [Documentation](https://docs.stacks.co)

---

Built with ❤️ on [Stacks](https://stacks.co) | Powered by [Clarity](https://clarity-lang.org)
