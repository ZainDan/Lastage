# Lastage - Theater Ticket Exchange with Anti-Scalping

A decentralized ticket marketplace built on the Stacks blockchain that prevents price gouging and scalping while ensuring fair access to theater events and live entertainment.

## Overview

Lastage revolutionizes the ticketing industry by implementing blockchain-based anti-scalping measures that protect both event organizers and attendees. The platform enables transparent, fair ticket sales and resales while preventing the exploitative practices common in traditional ticketing systems.

## Key Features

### Anti-Scalping Mechanisms

- **Price Caps**: Resale prices are automatically capped at 200% of the original ticket price and cannot fall below 50%, preventing extreme price gouging while allowing market-driven pricing
- **Resale Cooldown**: 24-hour (~144 blocks) cooldown period between ticket transfers prevents rapid flipping by bots and scalpers
- **Maximum Resale Limit**: Each ticket can only be resold 3 times maximum, reducing speculator profitability
- **Real-Time Verification**: Organizers can generate unique verification codes for venue entry, preventing ticket fraud

### User Protection

- **Reputation System**: Tracks purchase history, sales, and behavior to build trust in the marketplace
- **User Banning**: Contract administrators can ban malicious actors who violate platform rules
- **Transparent History**: All transactions are recorded on-chain for complete transparency and accountability

### Event Management

- **Verified Organizers**: Event organizers can be verified by administrators to build trust
- **Flexible Event Creation**: Organizers set event details, venue information, dates, total tickets, and base prices
- **Automatic Inventory Tracking**: System tracks tickets sold and prevents overselling

### Revenue Model

- **Fair Platform Fees**: 2.5% platform fee on secondary market sales
- **Direct Primary Sales**: Initial ticket sales go directly to event organizers
- **Automatic Distribution**: Smart contract automatically distributes funds to sellers and collects platform fees

## Smart Contract Architecture

### Data Structures

**Events**: Store event metadata including organizer, venue, date, ticket inventory, and pricing
**Tickets**: Track ownership, purchase history, resale count, verification status, and usage
**Listings**: Manage active secondary market listings with pricing and seller information
**User Stats**: Maintain reputation scores, transaction history, and ban status

### Core Functions

#### Event Management

```clarity
(create-event name venue event-date total-tickets base-price)
```
Create a new ticketed event with specified parameters.

```clarity
(mint-ticket event-id buyer seat-info)
```
Mint and sell an initial ticket (organizer only).

#### Secondary Market

```clarity
(list-ticket-for-resale ticket-id asking-price)
```
List a ticket on the secondary market with price validation.

```clarity
(purchase-resale-ticket listing-id)
```
Purchase a ticket from the secondary market with automatic fee distribution.

```clarity
(cancel-listing listing-id)
```
Cancel an active listing (seller only).

#### Verification

```clarity
(generate-verification-code ticket-id code)
```
Generate a unique verification code for venue entry (organizer only).

```clarity
(verify-and-use-ticket ticket-id verification-code)
```
Verify and mark a ticket as used at the venue (organizer only).

#### Administration

```clarity
(set-emergency-pause paused)
```
Emergency pause mechanism for contract maintenance or security incidents.

```clarity
(set-user-ban user banned)
```
Ban or unban users who violate platform policies.

```clarity
(verify-organizer organizer)
```
Verify legitimate event organizers.

### Read-Only Functions

```clarity
(get-event event-id)
(get-ticket ticket-id)
(get-listing listing-id)
(get-user-stats user)
(is-organizer-verified organizer)
(calculate-resale-price-range ticket-id)
(get-ticket-resale-eligibility ticket-id)
(get-platform-fee-for-price price)
(get-contract-info)
```

## Use Cases

### For Event Organizers

1. Create verified events with complete control over initial pricing
2. Mint tickets directly to buyers or through the platform
3. Generate verification codes for secure venue entry
4. Verify tickets at the door to prevent fraud
5. Receive primary sale revenue directly

### For Ticket Buyers

1. Purchase tickets at fair market prices without extreme markups
2. Resell tickets if plans change, within reasonable price ranges
3. Build reputation through honest transactions
4. View complete ticket history and authenticity
5. Receive verified, fraud-proof tickets

### For Secondary Market Participants

1. List tickets for resale with automatic price validation
2. Browse available tickets with transparent pricing
3. Complete secure transactions with automatic fund distribution
4. Track personal transaction history and reputation
5. Participate in a fair, regulated marketplace

## Technical Specifications

### Anti-Scalping Parameters

- **Maximum Price Multiplier**: 200% (2x original price)
- **Minimum Price Multiplier**: 50% (0.5x original price)
- **Resale Cooldown**: 144 blocks (~24 hours on Stacks)
- **Maximum Resales**: 3 transfers per ticket
- **Platform Fee**: 2.5% (250 basis points)

### Security Features

- Owner-only administrative functions
- Emergency pause mechanism for critical situations
- Comprehensive input validation on all transactions
- Protected STX transfers with error handling
- Time-based validations to prevent expired ticket sales

### Gas Optimization

- Efficient data structures minimizing storage operations
- Optimized calculations using basis points
- Short-circuit evaluation in validation logic
- Minimal on-chain data storage

## Deployment

The contract is designed for deployment on the Stacks blockchain and can be deployed using Clarinet or other Stacks development tools.

### Contract Constants

All anti-scalping parameters are defined as constants and can be reviewed in the contract code:
- `MAX-PRICE-MULTIPLIER`
- `MIN-PRICE-MULTIPLIER`
- `RESALE-COOLDOWN-BLOCKS`
- `MAX-RESALES`
- `PLATFORM-FEE-BASIS-POINTS`

## Integration Examples

### Creating an Event

```clarity
(contract-call? .lastage create-event 
    "Hamilton - Opening Night"
    "Broadway Theater"
    u2160000  ;; Block height of event
    u500      ;; Total tickets
    u1000000) ;; Base price in micro-STX
```

### Listing a Ticket for Resale

```clarity
(contract-call? .lastage list-ticket-for-resale
    u42       ;; Ticket ID
    u1500000) ;; Asking price (must be within caps)
```

### Purchasing from Secondary Market

```clarity
(contract-call? .lastage purchase-resale-ticket
    u10)      ;; Listing ID
```

## Business Model

### Revenue Streams

1. **Platform Fees**: 2.5% commission on all secondary market transactions
2. **Verification Services**: Optional premium features for organizers
3. **API Access**: Developer access to marketplace data

### Value Proposition

**For Fans**: Fair pricing, fraud protection, transparent history
**For Artists/Organizers**: Direct revenue, fan protection, brand control
**For the Platform**: Sustainable fee-based revenue, market growth

## Ecosystem Impact

### Problem Solved

The traditional ticketing industry suffers from:
- Scalper bots buying bulk inventory
- Extreme price gouging (often 10x+ face value)
- Fake tickets and fraud
- Lack of transparency in pricing
- Artists and fans losing value to middlemen

### Solution Provided

Lastage provides:
- Automated anti-scalping enforcement
- Price transparency and protection
- Fraud-proof verification system
- Fair secondary market for legitimate resales
- Value preservation for artists and fans

## Future Enhancements

- Multi-event season pass support
- Dynamic pricing algorithms
- Integration with NFT ticketing standards
- Mobile verification apps
- Analytics dashboard for organizers
- Auction mechanism for premium seats
- Charitable donation options for unsold tickets
- Integration with identity verification systems

## Security Considerations

- All administrative functions are owner-only
- Emergency pause capability for security incidents
- User banning system for bad actors
- Time-based validations prevent post-event sales
- Verification codes prevent ticket duplication
- STX transfers use safe error handling

## Acknowledgments

Built on the Stacks blockchain, leveraging Clarity's security-first design for safe, predictable smart contract execution. Designed to promote fair access to live entertainment while maintaining a sustainable marketplace for legitimate ticket resales.