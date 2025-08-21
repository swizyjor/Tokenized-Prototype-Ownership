# 🏭 Tokenized Prototype Ownership

> 🚀 A revolutionary smart contract that enables factories to mint NFTs of prototypes, allowing investors and buyers to fund production before physical rollout.

## 📋 Overview

This Clarity smart contract implements a comprehensive system for tokenizing prototype ownership. Factories can register, mint prototype NFTs, and secure funding from investors before moving to production. Each prototype is represented as an NFT with metadata and funding mechanisms built-in.

## ✨ Key Features

- 🏭 **Factory Registration**: Verified factory system with registration and verification
- 🎯 **Prototype Minting**: Create NFTs representing physical prototypes
- 💰 **Crowdfunding System**: Decentralized funding mechanism for prototypes
- 📊 **Production Tracking**: Monitor prototype status from concept to completion  
- 👥 **Investor Management**: Track all funders and their contributions
- ⏰ **Time-bound Funding**: Funding deadlines with withdrawal mechanisms
- 🔄 **Status Management**: Clear production lifecycle tracking

## 🛠️ Contract Functions

### Factory Management
- `register-factory(name)` - Register as a prototype factory
- `verify-factory(factory)` - Verify factory (owner only)
- `get-factory-data(factory)` - Get factory information

### Prototype Operations
- `mint-prototype(name, description, funding-goal, duration, metadata-uri)` - Create new prototype NFT
- `fund-prototype(prototype-id, amount)` - Fund a prototype with STX
- `start-production(prototype-id)` - Begin production phase
- `complete-production(prototype-id)` - Mark prototype as completed
- `transfer-prototype(token-id, sender, recipient)` - Transfer prototype NFT

### Funding & Recovery
- `withdraw-funding(prototype-id)` - Recover funds from failed prototypes
- `get-funding-amount(prototype-id, funder)` - Check individual funding
- `calculate-funding-progress(prototype-id)` - Get funding progress

### Read-Only Functions
- `get-prototype-data(prototype-id)` - Get complete prototype information
- `get-prototype-investors(prototype-id)` - List all prototype investors
- `get-factory-prototype(factory, index)` - Get factory's prototype by index
- `check-funding-deadline(prototype-id)` - Check if funding period ended

## 🎮 Usage Examples

### 1. Register as Factory
```clarity
(contract-call? .tokenized-prototype-ownership register-factory "InnovateTech Factory")
```

### 2. Mint Prototype NFT
```clarity
(contract-call? .tokenized-prototype-ownership mint-prototype
  "Smart Home Device"
  "Revolutionary IoT device for home automation"
  u1000000000  ;; 1000 STX funding goal
  u1440        ;; 1440 blocks funding duration
  (some "https://metadata.example.com/prototype/1"))
```

### 3. Fund a Prototype
```clarity
(contract-call? .tokenized-prototype-ownership fund-prototype u1 u100000000) ;; Fund 100 STX
```

### 4. Start Production
```clarity
(contract-call? .tokenized-prototype-ownership start-production u1)
```

## 📊 Prototype Lifecycle

```
Concept → Funded → Production → Completed
   ↓         ↓         ↓          ↓
 Minting   Funding   Building   Delivery
```

## 🔧 Production Statuses

- **concept**: Initial prototype state, open for funding
- **funded**: Funding goal reached, ready for production
- **production**: Manufacturing in progress
- **completed**: Prototype successfully produced

## 💡 Smart Contract Logic

### Factory Verification
Only verified factories can mint prototype NFTs, ensuring quality and accountability.

### Time-bound Funding
Each prototype has a funding deadline. If the goal isn't reached, investors can withdraw their funds.

### Investor Tracking
Up to 50 investors per prototype are tracked, with individual funding amounts recorded.

### NFT Ownership
Prototype NFTs can be transferred, allowing ownership trading and secondary markets.

## 🚨 Error Codes

| Code | Description |
|------|-------------|
| u100 | Owner only function |
| u101 | Not a verified factory |
| u102 | Not token owner |
| u103 | Prototype not found |
| u104 | Insufficient funding |
| u105 | Already funded |
| u106 | Not funded |
| u107 | Already in production |
| u108 | Not in production |
| u109 | Invalid status |

## 🔒 Security Features

- ✅ Factory verification system
- ✅ Ownership validation for all operations
- ✅ Time-based funding controls
- ✅ Secure STX transfers with error handling
- ✅ Input validation and bounds checking

## 🧪 Testing

Deploy and test using Clarinet:

```bash
clarinet check
clarinet console
```

## 📝 Contract Deployment

1. Deploy to testnet for testing
2. Verify factory registration works
3. Test complete prototype lifecycle
4. Deploy to mainnet when ready

## 🤝 Contributing

This contract is designed to be extensible. Potential enhancements:
- Revenue sharing mechanisms
- Advanced metadata standards
- Integration with physical IoT devices
- Multi-token funding support

---

Built with ❤️ using Clarity and Stacks blockchain
