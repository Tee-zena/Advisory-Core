# Advisory Core - Milestone-based Consulting Smart Contract

A decentralized consulting platform built on the Stacks blockchain using Clarity smart contracts. Advisory Core enables secure, milestone-based consulting agreements with automated escrow and payment processing.

## Overview

Advisory Core facilitates trustless consulting relationships between clients and consultants through:
- **Milestone-based project management** with predefined deliverables and payments
- **Automated escrow system** that holds funds securely until milestones are completed
- **Dispute resolution mechanism** for handling disagreements
- **Transparent fee structure** with platform fees automatically distributed

## Key Features

### 🎯 Project Management
- Create consulting projects with detailed descriptions
- Define multiple milestones with specific amounts and due dates
- Track project status throughout the lifecycle
- Support for up to 20 milestones per project

### 💰 Escrow Automation
- Clients fund projects upfront into secure escrow
- Payments automatically released upon milestone approval
- Platform fees (2.5% default) automatically deducted and distributed
- Transparent balance tracking

### ⚖️ Dispute Resolution
- Either party can create disputes for delivered work
- Contract owner can resolve disputes impartially
- Milestone status tracking prevents double payments

### 🔒 Security Features
- Proper authorization checks for all functions
- Status validation prevents invalid state transitions
- Escrow balance validation ensures sufficient funds
- Emergency functions for dispute resolution

## Contract Architecture

### Data Structures

#### Projects
```clarity
{
    client: principal,
    consultant: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    total-amount: uint,
    status: uint,
    created-at: uint,
    updated-at: uint
}
```

#### Milestones
```clarity
{
    project-id: uint,
    milestone-index: uint,
    title: (string-ascii 100),
    description: (string-ascii 300),
    amount: uint,
    status: uint,
    due-date: uint,
    delivered-at: (optional uint),
    approved-at: (optional uint)
}
```

### Status Constants

#### Project Status
- `STATUS_CREATED (0)` - Project created but not funded
- `STATUS_ACTIVE (1)` - Project funded and active
- `STATUS_PAUSED (2)` - Project temporarily paused
- `STATUS_COMPLETED (3)` - All milestones completed
- `STATUS_CANCELLED (4)` - Project cancelled

#### Milestone Status
- `MILESTONE_PENDING (0)` - Waiting for consultant to deliver
- `MILESTONE_IN_PROGRESS (1)` - Consultant working on milestone
- `MILESTONE_DELIVERED (2)` - Consultant has delivered, awaiting approval
- `MILESTONE_APPROVED (3)` - Client approved, payment released
- `MILESTONE_DISPUTED (4)` - Dispute created for this milestone

## Core Functions

### Client Functions

#### Create Project
```clarity
(create-project consultant title description total-amount)
```
Creates a new consulting project with specified consultant and terms.

#### Add Milestone
```clarity
(add-milestone project-id title description amount due-date)
```
Adds a milestone to an existing project (only during `STATUS_CREATED`).

#### Fund Project
```clarity
(fund-project project-id)
```
Transfers project funds to escrow and activates the project.

#### Approve Milestone
```clarity
(approve-milestone milestone-id)
```
Approves delivered work and releases payment to consultant.

### Consultant Functions

#### Deliver Milestone
```clarity
(deliver-milestone milestone-id)
```
Marks milestone as delivered and ready for client review.

### Dispute Functions

#### Create Dispute
```clarity
(create-dispute milestone-id reason)
```
Creates a dispute for a delivered milestone (available to both parties).

### Administrative Functions

#### Resolve Dispute
```clarity
(resolve-dispute dispute-id should-approve)
```
Resolves disputes (contract owner only). Pass `true` to approve milestone, `false` to reject.

#### Set Platform Fee
```clarity
(set-platform-fee-rate new-rate)
```
Updates platform fee rate (contract owner only, max 10%).

## Usage Workflow

### 1. Project Creation
```clarity
;; Client creates project
(contract-call? .advisory-core create-project 
  'SP1ABC...CONSULTANT 
  "Website Development" 
  "Build responsive e-commerce website" 
  u500000000) ;; 500 STX in microSTX
```

### 2. Add Milestones
```clarity
;; Client adds milestones
(contract-call? .advisory-core add-milestone 
  u1 
  "Design Phase" 
  "Complete UI/UX design mockups" 
  u150000000 
  u144720) ;; Due date in block height

(contract-call? .advisory-core add-milestone 
  u1 
  "Development Phase" 
  "Complete frontend development" 
  u200000000 
  u145000)
```

### 3. Fund Project
```clarity
;; Client funds the escrow
(contract-call? .advisory-core fund-project u1)
```

### 4. Milestone Delivery
```clarity
;; Consultant delivers work
(contract-call? .advisory-core deliver-milestone u1000)
```

### 5. Milestone Approval
```clarity
;; Client approves and releases payment
(contract-call? .advisory-core approve-milestone u1000)
```

## Read-Only Functions

### Get Project Details
```clarity
(get-project project-id)
```

### Get Milestone Details
```clarity
(get-milestone milestone-id)
```

### Get Project Milestones
```clarity
(get-project-milestones project-id)
```

### Get Escrow Balance
```clarity
(get-escrow-balance project-id)
```

### Get Dispute Details
```clarity
(get-dispute dispute-id)
```

## Error Codes

- `ERR_UNAUTHORIZED (100)` - User not authorized for this action
- `ERR_NOT_FOUND (101)` - Requested resource doesn't exist
- `ERR_INVALID_STATUS (102)` - Invalid status for requested action
- `ERR_INSUFFICIENT_FUNDS (103)` - Insufficient escrow balance
- `ERR_MILESTONE_NOT_READY (104)` - Milestone not ready for action
- `ERR_ALREADY_EXISTS (105)` - Resource already exists
- `ERR_INVALID_PARAMS (106)` - Invalid parameters provided

## Fee Structure

### Platform Fees
- **Default Rate**: 2.5% (250 basis points)
- **Maximum Rate**: 10% (1000 basis points)
- **Collection**: Automatically deducted when milestones are approved
- **Distribution**: Sent to contract owner address

### Fee Calculation
```clarity
platform-fee = (milestone-amount * platform-fee-rate) / 10000
consultant-payment = milestone-amount - platform-fee
```

## Security Considerations

### Authorization
- Only project participants can perform relevant actions
- Strict validation of project and milestone statuses
- Contract owner privileges limited to dispute resolution and fee management

### Fund Safety
- Escrow balances tracked separately from contract balance
- Payments only released upon explicit approval
- Balance validation prevents over-spending

### State Management
- Status transitions validated to prevent invalid states
- Milestone progression enforced through status checks
- Dispute system prevents payment during disagreements

## Deployment

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for deployment
- Sufficient STX for deployment costs

### Steps
1. Clone repository and navigate to contract directory
2. Run `clarinet check` to validate contract syntax
3. Test locally using `clarinet console`
4. Deploy to testnet/mainnet using `clarinet deploy`

### Configuration
```toml
# Clarinet.toml
[contracts.advisory-core]
path = "contracts/Advisory-Core.clar"
depends_on = []
```

## Testing

### Unit Tests
Run comprehensive tests covering:
- Project lifecycle management
- Milestone delivery and approval
- Escrow fund management
- Dispute resolution
- Error handling

```bash
npm install
npm test
```

### Integration Testing
Test complete workflows:
- Full project completion
- Dispute creation and resolution
- Multiple milestone projects
- Edge cases and error conditions

## Roadmap

### Phase 1 (Current)
- ✅ Basic milestone-based consulting
- ✅ Escrow automation
- ✅ Dispute resolution
- ✅ Platform fee management

### Phase 2 (Planned)
- ⏳ Multi-token support (SIP-010 tokens)
- ⏳ Reputation system for consultants
- ⏳ Automated milestone deadlines
- ⏳ Partial payment releases

### Phase 3 (Future)
- 🔮 Integration with identity providers
- 🔮 Advanced dispute arbitration
- 🔮 Template-based project creation
- 🔮 Analytics dashboard

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write comprehensive tests
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request with detailed description

## License

MIT License - see LICENSE file for details
