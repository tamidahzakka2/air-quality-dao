
## Overview

The Air Quality DAO establishes a permissionless ecosystem where anyone can register IoT air quality sensors, submit validated readings, and earn rewards based on data quality and consistency. The smart contract manages sensor registration, data submission verification, reward distribution, and governance through a token-weighted voting mechanism.

## Core Features

### Sensor Management
- Register IoT air quality sensors with unique identifiers
- Track sensor location coordinates and operational status
- Monitor sensor reputation scores based on data quality
- Deactivate sensors for maintenance or quality issues

### Data Submission System
- Submit air quality readings with timestamp validation
- Automatic quality scoring based on measurement parameters
- Track historical readings per sensor
- Prevent duplicate submissions within time windows

### Reward Distribution
- Earn tokens for verified sensor data submissions
- Bonus multipliers for high-quality readings
- Reputation-based reward scaling
- Track total rewards earned per contributor

### DAO Governance
- Proposal creation for system parameters
- Token-weighted voting mechanism
- Automatic proposal execution after vote threshold
- Treasury management for reward pool

### Treasury Operations
- Deposit tokens into reward pool
- Automated reward payouts from treasury
- Emergency withdrawal controls for governance
- Transparent balance tracking

## Smart Contract Architecture

The system uses a single comprehensive contract with the following data structures:

- **Sensor Registry**: Maps sensor IDs to operator details, location, status, and reputation
- **Data Records**: Stores air quality readings with quality scores and timestamps
- **Reward Tracking**: Maintains cumulative rewards per sensor operator
- **Governance Proposals**: Manages voting parameters and execution status
- **Treasury State**: Tracks total deposits and available reward pool

## Air Quality Metrics

Readings include standard environmental measurements:
- PM2.5 (particulate matter)
- PM10 (coarse particulate matter)
- CO2 levels (carbon dioxide)
- Temperature readings
- Humidity percentage

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Installation

```bash
npm install
```

### Development

Check contract syntax:
```bash
clarinet check
```

Run tests:
```bash
clarinet test
```

### Deployment

Deploy to testnet:
```bash
clarinet integrate
```

## Usage Examples

### Register a Sensor
```clarity
(contract-call? .air-quality-dao register-sensor 
  "sensor-001" 
  { latitude: 4050, longitude: 7414 })
```

### Submit Air Quality Data
```clarity
(contract-call? .air-quality-dao submit-reading
  "sensor-001"
  { pm25: u35, pm10: u50, co2: u410, temp: u22, humidity: u55 })
```

### Claim Rewards
```clarity
(contract-call? .air-quality-dao claim-rewards "sensor-001")
```

## Governance

Token holders can participate in governance by:
1. Creating proposals to adjust reward rates, quality thresholds, or other parameters
2. Voting on active proposals with voting power proportional to token holdings
3. Automatic execution of proposals that reach the required threshold

## Security Considerations

- Only registered sensor operators can submit readings for their sensors
- Time-based constraints prevent spam submissions
- Quality thresholds ensure data integrity
- Treasury withdrawals require governance approval
- Sensor reputation affects reward multipliers

## License

MIT License

## Contributing

Contributions welcome. Please ensure all contract changes pass `clarinet check` and include appropriate test coverage.
