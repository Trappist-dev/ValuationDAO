# ValuationDAO

Decentralized arbitration contract for property valuation disputes using expert validators and on-chain evidence submission for taxation fairness determination.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [Error Codes](#error-codes)
- [License](#license)

## Overview

ValuationDAO is a Clarity smart contract deployed on the Stacks blockchain that enables property owners to dispute tax valuations through a decentralized arbitration process. The system leverages expert validators who stake STX tokens to participate in voting on disputes, ensuring fair and unbiased taxation determinations.

### How It Works

1. **Property owners** create disputes when they believe their property tax valuation is unfair
2. **Validators** register by staking STX and build reputation through accurate participation
3. **Evidence** is submitted on-chain with cryptographic hashes for verification
4. **Voting** occurs during a defined period where validators cast weighted votes
5. **Resolution** is determined by majority vote, with the final valuation recorded permanently

## Features

### Dispute Management
- Create property valuation disputes with original and proposed valuations
- On-chain evidence submission with SHA-256 hash verification
- Maximum of 10 evidence submissions per dispute
- Complete dispute lifecycle tracking (Open, Voting, Resolved, Rejected)

### Validator System
- Stake-based validator registration (minimum 1 STX)
- Reputation scoring system that affects vote weight
- Participation tracking and accuracy metrics
- Stake withdrawal upon deactivation

### Voting Mechanism
- Time-limited voting periods (~1 day / 144 blocks)
- Reputation-weighted voting (1x, 2x, or 3x based on score)
- Minimum validator requirement for resolution (3 validators)
- Transparent vote tallying

### Protocol Economics
- Configurable filing fee (default 2.5% of original valuation)
- Treasury management for collected fees
- Owner-controlled fee adjustments (max 10%)

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Minimum Validator Stake | 1,000,000 microSTX (1 STX) |
| Voting Period | 144 blocks (~1 day) |
| Max Evidence Per Dispute | 10 |
| Min Validators for Resolution | 3 |
| Default Protocol Fee | 250 basis points (2.5%) |
| Max Protocol Fee | 1000 basis points (10%) |

### Data Structures

**Disputes**
- Property ID (64 character ASCII string)
- Owner principal
- Original and proposed valuations
- Status, evidence count, timestamps
- Vote tallies and final valuation

**Validators**
- Stake amount
- Reputation score (starts at 50)
- Participation and accuracy statistics
- Active status

**Evidence**
- Submitter principal
- 32-byte hash (SHA-256)
- UTF-8 description (max 256 characters)
- Submission timestamp

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- Stacks wallet with testnet/mainnet STX

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ValuationDAO.git
cd ValuationDAO
```

2. Install Clarinet if not already installed:
```bash
brew install clarinet
# or
curl -L https://github.com/hirosystems/clarinet/releases/download/v1.0.0/clarinet-linux-x64.tar.gz | tar xz
```

3. Verify installation:
```bash
cd ValuationDAO_contract
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Usage

### For Property Owners

#### Creating a Dispute

```clarity
;; Create a dispute for property "PROP-12345"
;; Original valuation: 500,000 STX, Proposed: 400,000 STX
(contract-call? .ValuationDAO create-dispute
  "PROP-12345"
  u500000000000  ;; Original valuation in microSTX
  u400000000000  ;; Proposed valuation in microSTX
)
```

#### Submitting Evidence

```clarity
;; Submit evidence hash and description
(contract-call? .ValuationDAO submit-evidence
  u1  ;; dispute-id
  0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef  ;; SHA-256 hash
  u"Comparable sales data from Q4 2024 showing lower market values"
)
```

#### Starting Voting

```clarity
;; Start the voting period (owner or admin only)
(contract-call? .ValuationDAO start-voting u1)
```

### For Validators

#### Registering as a Validator

```clarity
;; Register with 10 STX stake
(contract-call? .ValuationDAO register-validator u10000000)
```

#### Casting a Vote

```clarity
;; Vote to reduce valuation with suggested value
(contract-call? .ValuationDAO cast-vote
  u1      ;; dispute-id
  false   ;; false = support reduction, true = uphold original
  u420000000000  ;; suggested valuation
)
```

#### Deactivating and Withdrawing

```clarity
;; Deactivate validator status and withdraw stake
(contract-call? .ValuationDAO deactivate-validator)
```

### For Anyone

#### Resolving a Dispute

```clarity
;; Resolve after voting period ends
(contract-call? .ValuationDAO resolve-dispute u1)
```

### Reading Contract State

```clarity
;; Get dispute details
(contract-call? .ValuationDAO get-dispute u1)

;; Get validator information
(contract-call? .ValuationDAO get-validator 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Check if address is active validator
(contract-call? .ValuationDAO check-is-validator 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Get evidence for a dispute
(contract-call? .ValuationDAO get-evidence u1 u0)

;; Get property dispute history
(contract-call? .ValuationDAO get-property-history "PROP-12345")

;; Get protocol statistics
(contract-call? .ValuationDAO get-dispute-count)
(contract-call? .ValuationDAO get-total-validators)
(contract-call? .ValuationDAO get-protocol-fee)
(contract-call? .ValuationDAO get-treasury-balance)
```

## Contract Functions

### Public Functions

| Function | Description | Access |
|----------|-------------|--------|
| `register-validator` | Register as a validator by staking STX | Anyone |
| `deactivate-validator` | Deactivate status and withdraw stake | Registered validators |
| `create-dispute` | Create a new property valuation dispute | Anyone |
| `submit-evidence` | Submit evidence for an owned dispute | Dispute owner |
| `start-voting` | Begin the voting period | Dispute owner or admin |
| `cast-vote` | Vote on an active dispute | Active validators |
| `resolve-dispute` | Finalize dispute after voting ends | Anyone |
| `withdraw-treasury` | Withdraw protocol fees | Contract owner |
| `set-protocol-fee` | Update the protocol fee | Contract owner |

### Read-Only Functions

| Function | Description | Returns |
|----------|-------------|---------|
| `get-dispute` | Get dispute details by ID | Dispute tuple or none |
| `get-evidence` | Get evidence by dispute and index | Evidence tuple or none |
| `get-validator` | Get validator information | Validator tuple or none |
| `get-validator-vote` | Get validator's vote on dispute | Vote tuple or none |
| `get-property-history` | Get dispute history for property | History tuple or none |
| `get-dispute-count` | Get total disputes created | uint |
| `get-total-validators` | Get active validator count | uint |
| `get-protocol-fee` | Get current fee in basis points | uint |
| `get-treasury-balance` | Get accumulated fees | uint |
| `check-is-validator` | Check if address is active validator | bool |
| `get-status-name` | Convert status code to string | string |

## Deployment

### Testnet Deployment

1. Configure your testnet wallet in `Clarinet.toml`:
```toml
[accounts.deployer]
mnemonic = "your testnet mnemonic"
```

2. Deploy to testnet:
```bash
clarinet deployments apply -p testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet
2. Audit the contract code
3. Configure mainnet deployment settings
4. Deploy with sufficient STX for fees:
```bash
clarinet deployments apply -p mainnet
```

### Post-Deployment

1. Verify the contract on the Stacks Explorer
2. Initialize protocol parameters if needed
3. Announce validator registration opening
4. Monitor initial disputes and validator participation

## Security Considerations

### Access Control
- Only dispute owners can submit evidence for their disputes
- Only active validators with sufficient stake can vote
- Only the contract owner can withdraw treasury funds and modify fees
- Validators cannot vote twice on the same dispute

### Economic Security
- Minimum stake requirement prevents spam validator registration
- Reputation system incentivizes accurate voting
- Filing fees prevent frivolous disputes
- Stake lockup ensures validator commitment

### Voting Integrity
- Time-bounded voting periods prevent indefinite disputes
- Minimum validator requirement ensures adequate participation
- Weighted voting rewards consistent, accurate validators
- On-chain vote recording ensures transparency

### Known Limitations
- No slashing mechanism for malicious validators (reputation loss only)
- Final valuation is binary (original or proposed, not averaged)
- No appeal process after resolution
- Property ID validation is off-chain

### Recommendations
- Store evidence off-chain with on-chain hash verification (IPFS recommended)
- Implement front-end validation for property IDs
- Consider multi-sig for treasury withdrawals in production
- Monitor validator behavior for collusion patterns

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks permission for action |
| u101 | ERR-DISPUTE-NOT-FOUND | Dispute ID does not exist |
| u102 | ERR-DISPUTE-ALREADY-EXISTS | Duplicate dispute creation |
| u103 | ERR-DISPUTE-CLOSED | Dispute is no longer accepting actions |
| u104 | ERR-INVALID-STATUS | Action invalid for current status |
| u105 | ERR-VALIDATOR-NOT-FOUND | Validator address not registered |
| u106 | ERR-VALIDATOR-ALREADY-EXISTS | Address already registered as validator |
| u107 | ERR-NOT-VALIDATOR | Caller is not an active validator |
| u108 | ERR-ALREADY-VOTED | Validator already voted on dispute |
| u109 | ERR-EVIDENCE-LIMIT-REACHED | Maximum evidence count exceeded |
| u110 | ERR-INVALID-VALUATION | Valuation value is invalid |
| u111 | ERR-INSUFFICIENT-STAKE | Stake amount below minimum |
| u112 | ERR-VOTING-NOT-STARTED | Voting period has not begun |
| u113 | ERR-VOTING-ENDED | Voting period has concluded |
| u114 | ERR-VOTING-NOT-ENDED | Voting period still active |
| u115 | ERR-INVALID-PROPERTY-ID | Property ID is empty or invalid |
| u116 | ERR-ZERO-AMOUNT | Amount cannot be zero |

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

For questions, issues, or contributions, please open an issue on the repository or contact the development team.
