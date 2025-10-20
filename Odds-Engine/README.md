# Decentralized Sports Betting Protocol

A trustless peer-to-pool betting system built on the Stacks blockchain, enabling users to place wagers on sporting events with automated settlement, transparent odds calculation, and secure payout processing.

## Overview

This smart contract implements a decentralized sports betting platform where users can place bets on sporting events, track their betting history, and receive automated payouts based on event outcomes. The protocol includes built-in safety mechanisms such as daily spending limits, minimum/maximum bet amounts, and comprehensive event management.

## Features

- **Trustless Betting**: Place wagers on sporting events without intermediaries
- **Automated Settlement**: Event outcomes trigger automatic bet resolution
- **Daily Spending Limits**: Configurable daily betting limits for responsible gambling
- **Comprehensive Statistics**: Track individual bettor performance and event metrics
- **Batch Processing**: Efficiently settle multiple bets in a single transaction
- **Event Management**: Create and manage sporting events with customizable outcomes
- **Transparent Odds**: Locked odds at bet placement ensure fair payouts

## Contract Constants

### Bet Parameters
- **Minimum Wager**: 100,000,000 microunits (0.1 STX)
- **Maximum Wager**: 100,000,000,000,000 microunits (100,000 STX)
- **Minimum Odds**: 10,000 (1.0x)
- **Maximum Odds**: 1,000,000 (100.0x)
- **Odds Precision**: 10,000 (decimal precision factor)

### System Limits
- **Maximum User Bets Tracked**: 1,000 bets per user
- **Maximum Event Outcomes**: 10 possible outcomes per event
- **Daily Limit Reset**: 144 blocks (~24 hours)

### Bet Status Codes
- `1` - Pending
- `2` - Winner
- `3` - Loser
- `4` - Voided
- `5` - Refunded

### Event Status Codes
- `1` - Accepting Bets
- `2` - Betting Closed
- `3` - Results Finalized
- `4` - Event Cancelled

## Data Structures

### Wager Records
Each bet contains:
- Wager identifier
- Bettor address
- Sporting event ID
- Chosen outcome
- Stake amount
- Locked odds
- Maximum payout
- Current status
- Placement timestamp
- Settlement timestamp (optional)
- Final outcome (optional)

### Sporting Events
Each event contains:
- Event identifier
- Event description (max 128 characters)
- Sport category (max 64 characters)
- Betting window (open/close block heights)
- Current status
- Total amount wagered
- Available outcomes (up to 10)
- Winning outcome (optional)
- Event creator address

### Bettor Statistics
Tracks for each user:
- Lifetime bets placed
- Lifetime volume wagered
- Successful bets count
- Unsuccessful bets count
- Cumulative winnings

## Public Functions

### User Functions

#### `submit-wager`
Place a bet on a sporting event.

**Parameters:**
- `event-id` (uint): The ID of the sporting event
- `outcome-selection` (uint): The chosen outcome (1-10)
- `stake-amount` (uint): Amount to wager
- `odds-value` (uint): Current odds for the selection

**Returns:** Wager ID on success

**Validations:**
- Protocol must be active
- Stake amount within min/max limits
- Odds within acceptable range
- Event must be accepting bets
- Valid outcome selection
- Daily spending limit not exceeded

#### `revoke-wager`
Cancel a pending bet before betting closes.

**Parameters:**
- `wager-id` (uint): The ID of the wager to cancel

**Returns:** Boolean success indicator

**Requirements:**
- Must be called by the bettor
- Bet must be in pending status
- Betting window must still be open

### Administrative Functions (Owner Only)

#### `register-sporting-event`
Create a new sporting event for betting.

**Parameters:**
- `event-name` (string-ascii 128): Event description
- `sport-type` (string-ascii 64): Sport category
- `start-block` (uint): Block height when betting opens
- `end-block` (uint): Block height when betting closes
- `outcome-options` (list): Available betting outcomes (2-10)

**Returns:** Event ID on success

#### `terminate-event-betting`
Close betting on an event before the scheduled close time.

**Parameters:**
- `event-id` (uint): The event to close

#### `finalize-event-outcome`
Set the winning outcome for a completed event.

**Parameters:**
- `event-id` (uint): The event to finalize
- `winning-outcome-id` (uint): The winning outcome number

#### `adjust-wager-status`
Manually update a bet's status and outcome.

**Parameters:**
- `wager-id` (uint): The bet to update
- `updated-status` (uint): New status code
- `outcome-result` (optional uint): Final outcome

#### `batch-finalize-wagers`
Settle multiple bets in a single transaction.

**Parameters:**
- `settlement-batch` (list): List of up to 100 settlement records

**Record Format:**
```clarity
{bet-id: uint, status: uint, result: (optional uint)}
```

#### `emergency-void-wager`
Force void a pending bet in emergency situations.

**Parameters:**
- `wager-id` (uint): The bet to void

#### `modify-protocol-status`
Enable or disable the entire betting protocol.

**Parameters:**
- `operational-status` (bool): True to enable, false to disable

## Read-Only Functions

### `retrieve-wager-information`
Get detailed information about a specific bet.

**Parameters:**
- `wager-id` (uint)

**Returns:** Wager record or none

### `retrieve-bettor-wagers`
Get all bets placed by a specific user.

**Parameters:**
- `bettor-address` (principal)

**Returns:** List of wager records

### `calculate-expected-payout`
Calculate the payout amount for a bet based on its status.

**Parameters:**
- `wager-id` (uint)

**Returns:** Payout amount or none

### `retrieve-event-information`
Get detailed information about a sporting event.

**Parameters:**
- `event-id` (uint)

**Returns:** Event record or none

### `retrieve-event-metrics`
Get betting statistics for an event.

**Parameters:**
- `event-id` (uint)

**Returns:** Metrics record or none

### `retrieve-bettor-statistics`
Get performance statistics for a bettor.

**Parameters:**
- `bettor-address` (principal)

**Returns:** Statistics record or none

### `retrieve-protocol-statistics`
Get overall platform statistics.

**Returns:** Object containing:
- Total betting volume
- Total number of bets
- Platform enabled status