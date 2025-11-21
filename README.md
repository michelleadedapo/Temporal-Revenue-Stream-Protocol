# Temporal Revenue Stream Protocol

A robust Clarity smart contract for managing recurring payment streams on the Stacks blockchain. This protocol enables automated, time-based revenue distribution between payers and beneficiaries with built-in commission handling.

## Overview

The Temporal Revenue Stream Protocol allows users to establish automated payment streams that execute at regular intervals. Perfect for subscription services, recurring payments, salary distributions, or any use case requiring scheduled fund transfers.

## Core Features

### Stream Management
- **Establish Streams**: Create new recurring payment streams with customizable amounts and intervals
- **Execute Disbursements**: Process payments when they become due based on block height
- **Terminate Streams**: Cancel active streams (authorized by payer or beneficiary)
- **Reinstate Streams**: Reactivate previously terminated streams
- **Modify Values**: Update disbursement amounts (beneficiary-authorized)

### Payment Processing
- Automated payment splitting with protocol commission (2.5% default)
- Block-height-based scheduling for precise timing
- Comprehensive payment history tracking
- Batch processing support for multiple streams

### Access Control
- Protocol administrator functions for commission management
- Role-based permissions (payer vs. beneficiary)
- Maximum 10% commission cap for platform protection

## Key Components

### Data Structures

**Revenue Streams** - Core stream data:
- `payer`: Principal funding the stream
- `beneficiary`: Principal receiving payments
- `disbursement-value`: Amount per payment
- `cycle-duration`: Blocks between payments
- `genesis-block`: Stream creation block
- `stream-enabled`: Active/inactive status
- `cumulative-disbursements`: Total payments processed

**Stream Collections**:
- `payer-streams`: Up to 50 streams per payer
- `beneficiary-streams`: Up to 50 streams per beneficiary
- `stream-disbursements`: Complete payment history

## Public Functions

### `establish-stream`
Create a new revenue stream.

**Parameters:**
- `beneficiary` (principal): Payment recipient
- `disbursement-value` (uint): Amount per payment in microSTX
- `cycle-duration` (uint): Blocks between payments
- `stream-descriptor` (string-ascii 256): Metadata/description

**Returns:** Stream ID (uint)

### `execute-disbursement`
Process a due payment for a stream.

**Parameters:**
- `stream-id` (uint): ID of the stream to process

**Returns:** Payment details (disbursement number, value, commission)

**Requirements:**
- Stream must be active
- Current block height ≥ upcoming disbursement block
- Payer must have sufficient STX balance

### `terminate-stream`
Deactivate an active stream.

**Parameters:**
- `stream-id` (uint): ID of stream to terminate

**Authorization:** Payer or beneficiary only

### `reinstate-stream`
Reactivate a terminated stream.

**Parameters:**
- `stream-id` (uint): ID of stream to reinstate

**Authorization:** Payer only

### `modify-disbursement-value`
Update the payment amount for a stream.

**Parameters:**
- `stream-id` (uint): ID of stream to modify
- `updated-value` (uint): New payment amount

**Authorization:** Beneficiary only

### `execute-multiple-disbursements`
Process multiple streams in a single transaction.

**Parameters:**
- `stream-ids` (list 10 uint): List of stream IDs to process

**Returns:** List of execution results

## Read-Only Functions

- `retrieve-stream`: Get complete stream data
- `retrieve-payer-streams`: List all streams for a payer
- `retrieve-beneficiary-streams`: List all streams for a beneficiary
- `retrieve-disbursement-record`: Get specific payment details
- `check-disbursement-eligibility`: Verify if payment is due
- `retrieve-upcoming-disbursement-value`: Get next payment amount
- `retrieve-protocol-commission`: Get current commission rate

## Admin Functions

### `configure-protocol-commission`
Update the platform commission rate.

**Parameters:**
- `updated-commission` (uint): New rate in basis points (max 1000 = 10%)

**Authorization:** Protocol administrator only

## Error Codes

- `u100`: Admin restricted
- `u101`: Stream absent
- `u102`: Access denied
- `u103`: Duplicate entry
- `u104`: Value invalid
- `u105`: Duration invalid
- `u106`: Stream dormant
- `u107`: Transfer failure
- `u108`: Premature claim
- `u109`: Termination duplicate

## Usage Example

```clarity
;; Create a stream paying 1000 STX every 144 blocks (~24 hours)
(contract-call? .temporal-revenue-stream establish-stream
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; beneficiary
    u1000000000  ;; 1000 STX in microSTX
    u144  ;; ~24 hours at 10 min/block
    "Monthly subscription - Premium Plan"
)

;; Execute payment when due
(contract-call? .temporal-revenue-stream execute-disbursement u1)
```

## Security Considerations

1. **Self-payment Prevention**: Payers cannot be beneficiaries of their own streams
2. **Commission Cap**: Maximum 10% protocol fee prevents excessive charges
3. **Dual Authorization**: Both parties can terminate streams for flexibility
4. **Balance Requirement**: Payers must maintain sufficient STX for disbursements
5. **Immutable Administrator**: Protocol administrator set at deployment

## Limitations

- Maximum 50 streams per principal (payer or beneficiary)
- Batch processing limited to 10 streams per transaction
- No automatic execution - requires manual triggering when due
- Block-height-based timing (not wall-clock time)

