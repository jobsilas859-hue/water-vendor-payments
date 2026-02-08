## Overview

A blockchain-based solution for managing transparent water delivery transactions between vendors and customers. This system ensures accountability through on-chain payment verification and delivery confirmation, eliminating disputes and building trust in local water distribution networks.

## Problem Statement

Local water vendors often face challenges with:
- Payment disputes between customers and delivery personnel
- Lack of transparent delivery tracking
- Manual reconciliation of orders and payments
- Trust issues in cash-based transactions
- No verifiable delivery history

## Solution

This smart contract provides:
- **Escrow-based payments**: Funds held securely until delivery confirmation
- **Delivery verification**: Multi-party confirmation system
- **Vendor reputation tracking**: Performance metrics for accountability
- **Dispute resolution**: Time-based automatic resolution with override capability
- **Complete transaction history**: Immutable record of all deliveries

## Core Features

### For Customers
- Place orders with escrowed payment
- Confirm deliveries to release funds
- View order history and spending
- Cancel unprocessed orders

### For Vendors
- Accept and fulfill orders
- Track pending deliveries
- Build reputation through completed orders
- Withdraw earnings securely

### For Administrators
- Monitor system-wide metrics
- Handle disputes when needed
- Manage vendor registrations
- Emergency pause capability

## Smart Contract Architecture

### Data Structures

- **Orders**: Track each water delivery request with quantity, amount, and status
- **Vendor Profiles**: Store vendor information and performance metrics
- **Payment Records**: Maintain balance and transaction history
- **Delivery Confirmations**: Record proof of successful deliveries

### Key Functions

1. **register-vendor**: Onboard new water vendors
2. **place-order**: Customer creates delivery request with payment
3. **accept-order**: Vendor commits to fulfilling the order
4. **confirm-delivery**: Customer verifies receipt and releases payment
5. **cancel-order**: Handle cancellations with refund logic
6. **resolve-dispute**: Administrative dispute handling
7. **withdraw-earnings**: Vendor claims accumulated funds

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
clarinet check
clarinet test
```

### Testing

Run the test suite:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## Usage Examples

### Register as Vendor
```clarity
(contract-call? .water-vendor-payments register-vendor 
  u1000 
  "Fresh Water Supplies" 
  "Downtown delivery area")
```

### Place Order
```clarity
(contract-call? .water-vendor-payments place-order 
  'ST1VENDOR... 
  u5 
  u500 
  "123 Main Street")
```

### Confirm Delivery
```clarity
(contract-call? .water-vendor-payments confirm-delivery u1)
```

## Security Considerations

- All payments held in escrow until confirmation
- Time-locked dispute resolution
- Administrative controls for emergency situations
- Vendor reputation system prevents bad actors
- Read-only functions for transparency

## Contract Status Values

- `pending`: Order placed, awaiting vendor acceptance
- `accepted`: Vendor confirmed, in progress
- `delivered`: Customer confirmed receipt
- `cancelled`: Order cancelled with refund
- `disputed`: Under review by administrator

## Future Enhancements

- Multi-token payment support
- Subscription-based ordering
- Route optimization data
- Customer ratings and feedback
- Bulk ordering discounts
- Automated scheduling

## License

MIT License

## Support

For questions or issues, please refer to the Clarinet documentation or Stacks community resources.
