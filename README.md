
## Overview

RouteFi is a blockchain-based smart contract system for managing tokenized shipping routes through stake-based access control. The platform enables shipping companies, logistics providers, and carriers to stake tokens to gain access to premium shipping routes, manage route availability, and earn rewards based on route utilization.

## Core Features

### Route Management
- Create and register new shipping routes with unique identifiers
- Define route parameters: origin, destination, capacity, and stake requirements
- Set route status (active, inactive, maintenance)
- Track total capacity and current utilization

### Stake-Based Access
- Stake tokens to gain access to specific routes
- Minimum stake requirements per route
- Lock periods to prevent stake manipulation
- Automatic stake release after lock period
- Slash stakes for violations or non-compliance

### Route Allocation
- Request route access by staking required amount
- Queue system for oversubscribed routes
- Priority allocation based on stake amount
- Route reservation system with time limits

### Rewards & Economics
- Earn rewards for successful route utilization
- Distribution based on stake weight and usage
- Penalty system for route misuse
- Route owner commission on stakes

### Governance
- Route owners can update parameters
- Emergency pause functionality
- Access control for administrative functions

## Technical Stack

- **Language**: Clarity (Stacks Blockchain)
- **Development Tool**: Clarinet
- **Testing Framework**: Clarinet Test Suite

## Contract Architecture

The system consists of a single smart contract that manages:
- Route registry and metadata
- Staking mechanism and balances
- Access control and permissions
- Reward distribution logic
- Administrative functions

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd routefi

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

## Usage

### Creating a Route

Route owners can register new shipping routes with parameters:
- Route ID (unique identifier)
- Origin and destination locations
- Total capacity (in units)
- Minimum stake requirement (in tokens)
- Lock period (in blocks)

### Staking for Access

Users stake tokens to gain access to routes:
1. Check route availability and requirements
2. Stake minimum required amount
3. Receive access credentials
4. Utilize route within allocated capacity

### Claiming Rewards

After successful route utilization:
1. Complete shipping operation
2. Submit proof of completion
3. Claim proportional rewards
4. Unstake tokens after lock period

## Security Features

- Principal-based authentication
- Stake lock periods to prevent abuse
- Emergency pause mechanism
- Access control for critical functions
- Input validation on all parameters

## Economic Model

- **Stake Requirements**: Variable per route based on demand
- **Lock Periods**: Prevents rapid stake/unstake manipulation
- **Rewards**: Distributed proportionally to stake weight
- **Penalties**: Applied for violations or failed operations

## Development

### Project Structure

```
routefi/
├── contracts/
│   └── routefi.clar          # Main contract
├── tests/
│   └── routefi.test.ts       # Test suite
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── docs/                      # Documentation
├── Clarinet.toml             # Project configuration
└── README.md
```

### Running Tests

```bash
clarinet test
```

### Deploying

```bash
# Deploy to devnet
clarinet deployments apply -p <devnet-plan>
```

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

MIT License

## Support

For questions and support, please open an issue in the repository.

---

Built with Clarinet and Clarity for the Stacks blockchain.
