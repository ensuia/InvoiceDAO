# InvoiceDAO

A decentralized, community-governed invoicing platform built on Stacks blockchain with integrated dispute resolution mechanisms and secure escrow services.

## Overview

InvoiceDAO enables trustless invoice management between parties by holding payments in escrow and providing a decentralized governance system for dispute resolution. The platform leverages smart contracts written in Clarity to ensure transparent, secure, and automated payment flows while giving the community the power to resolve conflicts fairly.

## Features

### Core Invoicing
- **Invoice Creation**: Service providers can create invoices specifying payer, amount, and description
- **Escrow-Based Payments**: Payments are held securely in smart contract escrow until completion
- **Invoice Management**: Track invoice lifecycle from creation through completion or cancellation
- **Status Tracking**: Monitor invoices through various states (pending, paid, completed, disputed, cancelled)

### Dispute Resolution
- **Community Governance**: Token-weighted voting system for dispute resolution
- **Transparent Process**: 144-block (~24 hour) voting period for fair deliberation
- **Automatic Resolution**: Smart contract automatically distributes funds based on vote outcomes
- **Minimum Threshold**: Requires minimum of 3 votes to ensure adequate participation

### Security & Trust
- **Escrow Protection**: Funds locked in contract until dispute resolution or completion
- **Authorization Checks**: Only authorized parties can perform specific actions
- **Platform Fee**: Configurable 2% platform fee (maximum 10%) for sustainability
- **Immutable Records**: All transactions and votes recorded on-chain

### Governance
- **Voting Power Registration**: Users can register to participate in dispute resolution
- **Vote Tracking**: Prevents double-voting and ensures vote integrity
- **Decentralized Decision Making**: No single authority controls dispute outcomes

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks Blockchain
- **Smart Contract Language**: Clarity v2
- **Epoch**: 2.5

### Contract Constants
- **Voting Period**: 144 blocks (~24 hours)
- **Minimum Votes Required**: 3
- **Default Platform Fee**: 2%
- **Maximum Platform Fee**: 10%

### Invoice Status Codes
- `1` - PENDING: Invoice created, awaiting payment
- `2` - PAID: Payment received and held in escrow
- `3` - COMPLETED: Funds released to creator
- `4` - DISPUTED: Dispute opened, voting in progress
- `5` - CANCELLED: Invoice cancelled by creator

### Data Structures

**Invoice**
```clarity
{
  creator: principal,
  payer: principal,
  amount: uint,
  description: (string-utf8 256),
  status: uint,
  created-at: uint,
  paid-at: (optional uint),
  completed-at: (optional uint),
  dispute-id: (optional uint)
}
```

**Dispute**
```clarity
{
  invoice-id: uint,
  initiator: principal,
  reason: (string-utf8 256),
  created-at: uint,
  votes-for-creator: uint,
  votes-for-payer: uint,
  resolved: bool,
  resolution-block: (optional uint),
  winner: (optional principal)
}
```

**Escrow**
```clarity
{
  amount: uint,
  locked: bool
}
```

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity smart contract development tool
- [Node.js](https://nodejs.org/) v14 or higher (optional, for testing)
- [Stacks Wallet](https://www.hiro.so/wallet) for deployment and interaction

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd InvoiceDAO
```

2. Navigate to the contract directory:
```bash
cd InvoiceDAO_contract
```

3. Verify contract syntax:
```bash
clarinet check
```

4. Run tests (if available):
```bash
clarinet test
```

5. Start local development environment:
```bash
clarinet console
```

## Usage Examples

### Creating an Invoice

```clarity
;; Create an invoice for 1000 STX
(contract-call? .InvoiceDAO create-invoice
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ;; payer address
  u1000000                                      ;; amount in microSTX
  u"Web development services - Q1 2024"        ;; description
)
;; Returns: (ok u1)  ;; invoice-id
```

### Registering as a Voter

```clarity
;; Register with voting power of 100
(contract-call? .InvoiceDAO register-voter u100)
;; Returns: (ok true)
```

### Paying an Invoice

```clarity
;; Pay invoice #1
(contract-call? .InvoiceDAO pay-invoice u1)
;; Returns: (ok true)
;; Note: Transfers specified amount from caller to escrow
```

### Completing an Invoice (Happy Path)

```clarity
;; Payer releases payment to creator
(contract-call? .InvoiceDAO complete-invoice u1)
;; Returns: (ok true)
;; Note: Transfers amount minus 2% fee to creator
```

### Creating a Dispute

```clarity
;; Either party can initiate a dispute
(contract-call? .InvoiceDAO create-dispute
  u1                                            ;; invoice-id
  u"Services not completed as agreed"          ;; reason
)
;; Returns: (ok u1)  ;; dispute-id
```

### Voting on a Dispute

```clarity
;; Vote for creator (true) or payer (false)
(contract-call? .InvoiceDAO vote-on-dispute
  u1      ;; dispute-id
  true    ;; vote-for-creator
)
;; Returns: (ok true)
```

### Resolving a Dispute

```clarity
;; After voting period ends and minimum votes reached
(contract-call? .InvoiceDAO resolve-dispute u1)
;; Returns: (ok principal)  ;; winning party's address
```

### Cancelling an Invoice

```clarity
;; Creator can cancel unpaid invoice
(contract-call? .InvoiceDAO cancel-invoice u1)
;; Returns: (ok true)
```

### Read-Only Functions

```clarity
;; Get invoice details
(contract-call? .InvoiceDAO get-invoice u1)

;; Get dispute details
(contract-call? .InvoiceDAO get-dispute u1)

;; Get escrow details
(contract-call? .InvoiceDAO get-escrow u1)

;; Check voting power
(contract-call? .InvoiceDAO get-voting-power 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Check if user voted
(contract-call? .InvoiceDAO has-voted u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get platform fee percentage
(contract-call? .InvoiceDAO get-platform-fee)

;; Get total invoice count
(contract-call? .InvoiceDAO get-invoice-count)

;; Get total dispute count
(contract-call? .InvoiceDAO get-dispute-count)
```

## Contract Functions Documentation

### Public Functions

#### `register-voter`
Registers a user to participate in dispute resolution voting.
- **Parameters**: `voting-power` (uint) - The voting weight for this user
- **Authorization**: Any user (one-time registration)
- **Returns**: `(ok true)` on success
- **Errors**: `err-already-exists` if already registered

#### `create-invoice`
Creates a new invoice with specified payer, amount, and description.
- **Parameters**:
  - `payer` (principal) - Address of the payment recipient
  - `amount` (uint) - Invoice amount in microSTX
  - `description` (string-utf8 256) - Invoice description
- **Authorization**: Any user
- **Returns**: `(ok invoice-id)` - The newly created invoice ID
- **Errors**: `err-invalid-amount`, `err-self-dispute`

#### `pay-invoice`
Pays an invoice by transferring funds to escrow.
- **Parameters**: `invoice-id` (uint) - ID of invoice to pay
- **Authorization**: Invoice payer only
- **Returns**: `(ok true)` on success
- **Errors**: `err-not-found`, `err-unauthorized`, `err-invalid-status`

#### `complete-invoice`
Releases escrowed funds to invoice creator (normal completion).
- **Parameters**: `invoice-id` (uint) - ID of invoice to complete
- **Authorization**: Invoice payer only
- **Returns**: `(ok true)` on success
- **Errors**: `err-not-found`, `err-unauthorized`, `err-invalid-status`
- **Side Effects**: Transfers amount minus platform fee to creator

#### `create-dispute`
Initiates a dispute for a paid invoice.
- **Parameters**:
  - `invoice-id` (uint) - Invoice to dispute
  - `reason` (string-utf8 256) - Dispute reason
- **Authorization**: Invoice creator or payer only
- **Returns**: `(ok dispute-id)` - The newly created dispute ID
- **Errors**: `err-not-found`, `err-unauthorized`, `err-invalid-status`
- **Side Effects**: Locks escrow, changes invoice status to DISPUTED

#### `vote-on-dispute`
Casts a vote on an active dispute.
- **Parameters**:
  - `dispute-id` (uint) - Dispute to vote on
  - `vote-for-creator` (bool) - true for creator, false for payer
- **Authorization**: Registered voters only
- **Returns**: `(ok true)` on success
- **Errors**: `err-not-found`, `err-unauthorized`, `err-already-voted`, `err-dispute-not-active`
- **Notes**: Cannot vote after voting period expires

#### `resolve-dispute`
Resolves a dispute after voting period ends and distributes funds to winner.
- **Parameters**: `dispute-id` (uint) - Dispute to resolve
- **Authorization**: Any user (after voting period)
- **Returns**: `(ok principal)` - Address of winning party
- **Errors**: `err-not-found`, `err-dispute-not-active`, `err-invalid-status`
- **Requirements**: Voting period ended, minimum votes reached

#### `cancel-invoice`
Cancels an unpaid invoice.
- **Parameters**: `invoice-id` (uint) - Invoice to cancel
- **Authorization**: Invoice creator only
- **Returns**: `(ok true)` on success
- **Errors**: `err-not-found`, `err-unauthorized`, `err-invalid-status`
- **Notes**: Only works for PENDING invoices

#### `set-platform-fee`
Updates the platform fee percentage.
- **Parameters**: `new-fee` (uint) - New fee percentage (0-10)
- **Authorization**: Contract owner only
- **Returns**: `(ok true)` on success
- **Errors**: `err-owner-only`, `err-invalid-amount`

### Read-Only Functions

#### `get-invoice`
Retrieves invoice details by ID.
- **Parameters**: `invoice-id` (uint)
- **Returns**: `(ok (optional invoice))` - Invoice data or none

#### `get-dispute`
Retrieves dispute details by ID.
- **Parameters**: `dispute-id` (uint)
- **Returns**: `(ok (optional dispute))` - Dispute data or none

#### `get-escrow`
Retrieves escrow details for an invoice.
- **Parameters**: `invoice-id` (uint)
- **Returns**: `(ok (optional escrow))` - Escrow data or none

#### `get-voting-power`
Gets voting power for a specific address.
- **Parameters**: `voter` (principal)
- **Returns**: `(ok uint)` - Voting power (0 if not registered)

#### `has-voted`
Checks if a user has voted on a dispute.
- **Parameters**:
  - `dispute-id` (uint)
  - `voter` (principal)
- **Returns**: `(ok bool)` - true if voted, false otherwise

#### `get-platform-fee`
Gets current platform fee percentage.
- **Returns**: `(ok uint)` - Current fee percentage

#### `get-invoice-count`
Gets total number of invoices created.
- **Returns**: `(ok uint)` - Total invoice count

#### `get-dispute-count`
Gets total number of disputes created.
- **Returns**: `(ok uint)` - Total dispute count

## Deployment Guide

### Testnet Deployment

1. Configure Clarinet for testnet:
```bash
cd InvoiceDAO_contract
```

2. Update `settings/Testnet.toml` with your deployment configuration (if needed).

3. Deploy to testnet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Thoroughly test on testnet before mainnet deployment.

2. Configure mainnet settings in `settings/Mainnet.toml`.

3. Generate mainnet deployment plan:
```bash
clarinet deployments generate --mainnet
```

4. Review the deployment plan carefully.

5. Deploy to mainnet:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Steps

1. Verify contract deployment on Stacks explorer.

2. Note the contract principal address for frontend integration.

3. Initialize governance by having early users register as voters.

4. Consider adjusting platform fee if needed using `set-platform-fee`.

## Security Notes

### Audit Recommendations
- This contract has not been professionally audited. A security audit is strongly recommended before mainnet deployment.
- Pay special attention to escrow logic, vote counting, and fund distribution mechanisms.
- Test all edge cases thoroughly, especially dispute resolution scenarios.

### Known Considerations

**Governance Token Simplification**
- Current implementation uses a simple map for voting power registration
- Production systems should integrate with a proper SIP-010 fungible token
- Consider implementing delegation and time-locked voting power

**Voting Period**
- 144 blocks (~24 hours) may be too short for some disputes
- Consider making voting period configurable or longer

**Minimum Votes**
- Minimum of 3 votes may be insufficient for large-value disputes
- Consider implementing dynamic thresholds based on invoice amount

**Platform Fee Storage**
- Platform fees are sent directly to contract owner
- Consider implementing a treasury contract for fee management

**Dispute Initiation**
- Anyone involved in the invoice can create a dispute
- Consider adding cooldown periods or deposit requirements to prevent spam

### Best Practices

1. **Test Thoroughly**: Use Clarinet console to test all scenarios before deployment.

2. **Start Small**: Begin with low-value invoices to build community trust.

3. **Active Governance**: Ensure sufficient voters are registered before disputes arise.

4. **Monitor Activity**: Track contract usage and dispute patterns for potential improvements.

5. **Upgrade Path**: Consider implementing contract upgradeability or migration strategy.

6. **User Education**: Provide clear documentation to users about dispute process and voting responsibilities.

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Only contract owner can perform this action |
| u101 | err-not-found | Requested resource not found |
| u102 | err-unauthorized | Caller not authorized for this action |
| u103 | err-already-exists | Resource already exists |
| u104 | err-invalid-status | Invalid status for this operation |
| u105 | err-insufficient-funds | Insufficient funds for operation |
| u106 | err-already-voted | User has already voted on this dispute |
| u107 | err-dispute-not-active | Dispute is not in active voting state |
| u108 | err-invalid-amount | Invalid amount specified |
| u109 | err-self-dispute | Cannot create invoice with self as payer |

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request with clear description

## License

This project is provided as-is for educational and development purposes. Please ensure appropriate licensing before commercial use.

## Support

For questions, issues, or feature requests, please open an issue in the repository.

## Roadmap

Potential future enhancements:
- Integration with SIP-010 governance token
- Milestone-based payments
- Recurring invoice support
- Multi-signature approval for large invoices
- Reputation system for users
- Insurance pool for dispute coverage
- Cross-chain payment support
- Enhanced dispute evidence submission
- Automated arbitration scoring
- DAO treasury management

---

Built with Clarity on Stacks blockchain.
