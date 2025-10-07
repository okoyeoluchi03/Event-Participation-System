# Verifiable Event Attendance & Rewards Protocol

## Overview

A decentralized smart contract system built on Stacks blockchain that enables event organizers to create events, track participant attendance, verify participation through authorized verifiers, and automatically distribute cryptocurrency rewards based on verified attendance.

## Key Features

- **Event Management**: Create and manage events with configurable parameters
- **Attendance Tracking**: Check-in/check-out system with duration calculation
- **Verification System**: Authorized verifiers validate participant attendance
- **Automated Rewards**: Tiered reward distribution based on participation duration
- **Treasury Management**: Secure fund handling for reward distribution
- **Access Control**: Role-based permissions for admins and verifiers

## Architecture

### Core Components

1. **Event Creation**: Administrators create events with specific reward structures
2. **Attendance Recording**: Participants check in and out during event periods
3. **Verification**: Authorized verifiers confirm legitimate participation
4. **Reward Distribution**: Verified participants claim rewards after event completion

### Data Structures

**Events Map**
- Event metadata (title, description)
- Time parameters (start block, end block)
- Reward configuration (base reward, bonus reward)
- Minimum participation requirements
- Organizer information and active status

**Attendance Records Map**
- Check-in and check-out block heights
- Total attendance duration
- Verification status

**Verification Metadata Map**
- Verifier identity
- Verification timestamp

**Claimed Rewards Map**
- Amount claimed
- Claim timestamp
- Reward tier achieved

## Constants and Limits

### Duration Constraints
- Maximum event duration: 52,560 blocks (approximately 365 days)
- Minimum event duration: 144 blocks (approximately 1 day)

### Reward Limits
- Maximum reward per participant: 1,000,000,000,000 microSTX

### Text Constraints
- Event title: 3-50 characters
- Event description: 10-200 characters
- No leading or trailing whitespace allowed

## Public Functions

### Administrative Functions

**create-event**
```clarity
(create-event (title (string-ascii 50)) 
              (description (string-ascii 200))
              (start-block uint)
              (duration-blocks uint)
              (base-reward uint)
              (bonus-reward uint)
              (min-participation-blocks uint))
```
Creates a new event with specified parameters. Only callable by contract administrator.

**deactivate-event**
```clarity
(deactivate-event (event-id uint))
```
Deactivates an event, preventing new check-ins and verifications. Only callable by administrator.

**add-verifier**
```clarity
(add-verifier (verifier principal))
```
Authorizes a new address to verify attendance. Only callable by administrator.

**remove-verifier**
```clarity
(remove-verifier (verifier principal))
```
Revokes verifier authorization. Only callable by administrator.

**deposit-funds**
```clarity
(deposit-funds (amount uint))
```
Deposits STX into treasury for reward distribution. Callable by anyone.

**withdraw-funds**
```clarity
(withdraw-funds (amount uint))
```
Withdraws STX from treasury. Only callable by administrator.

### Participant Functions

**check-in**
```clarity
(check-in (event-id uint))
```
Records participant arrival at event. Must be called during active event window.

**check-out**
```clarity
(check-out (event-id uint))
```
Records participant departure and calculates total attendance duration.

**claim-reward**
```clarity
(claim-reward (event-id uint))
```
Claims rewards for verified attendance after event completion. Automatically calculates total reward based on participation duration.

### Verifier Functions

**verify-attendance**
```clarity
(verify-attendance (event-id uint) (participant principal))
```
Verifies a participant's attendance record. Only callable by authorized verifiers. Verifiers cannot verify their own attendance.

## Read-Only Functions

- `get-admin`: Returns current contract administrator
- `get-event-details`: Retrieves complete event information
- `get-attendance-record`: Fetches participant attendance data
- `get-claim-details`: Returns reward claim information
- `is-authorized-verifier`: Checks verifier authorization status
- `does-event-exist`: Validates event existence
- `can-verify-attendance`: Determines if attendance is eligible for verification
- `get-verification-info`: Retrieves verification metadata
- `get-full-verification-status`: Returns comprehensive verification status

## Reward Calculation

Participants receive rewards based on a two-tier system:

1. **Base Reward**: Awarded to all verified attendees
2. **Bonus Reward**: Additional reward for participants meeting minimum attendance duration

Total Reward = Base Reward + (Bonus Reward if duration >= minimum participation)

## Error Codes

### Authorization Errors
- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-VERIFIER-ALREADY-AUTHORIZED (u1003)`: Verifier is already authorized
- `ERR-VERIFIER-NOT-AUTHORIZED (u1004)`: Verifier is not authorized
- `ERR-INVALID-PRINCIPAL-ADDRESS (u1002)`: Invalid address provided

### Reward Errors
- `ERR-REWARD-ALREADY-CLAIMED (u101)`: Reward has been claimed
- `ERR-NO-REWARD-AVAILABLE (u104)`: No reward to claim
- `ERR-INSUFFICIENT-TREASURY-BALANCE (u106)`: Insufficient funds in treasury

### Event Status Errors
- `ERR-EVENT-NOT-FINISHED (u102)`: Event is still ongoing
- `ERR-EVENT-EXPIRED (u103)`: Event has ended
- `ERR-EVENT-NOT-FOUND (u105)`: Event does not exist
- `ERR-DUPLICATE-EVENT-REGISTRATION (u108)`: Already registered for event
- `ERR-EVENT-CURRENTLY-INACTIVE (u120)`: Event is not active
- `ERR-EVENT-ALREADY-DEACTIVATED (u1006)`: Event already deactivated

### Configuration Errors
- `ERR-INVALID-DURATION-RANGE (u107)`: Invalid event duration
- `ERR-INVALID-START-TIME (u110)`: Event start time invalid
- `ERR-INVALID-REWARD-CONFIGURATION (u111)`: Reward amounts invalid
- `ERR-INVALID-MINIMUM-PARTICIPATION (u112)`: Invalid minimum participation
- `ERR-INVALID-EVENT-TITLE (u2000)`: Title validation failed
- `ERR-INVALID-EVENT-DESCRIPTION (u2001)`: Description validation failed
- `ERR-INVALID-TEXT-FORMAT (u2002)`: Text format invalid

### Attendance Errors
- `ERR-MISSING-CHECK-IN-RECORD (u121)`: No check-in record found
- `ERR-ATTENDANCE-ALREADY-VERIFIED (u122)`: Attendance already verified
- `ERR-INVALID-PARTICIPANT-ADDRESS (u123)`: Invalid participant address

### Treasury Errors
- `ERR-INVALID-DEPOSIT-AMOUNT (u1005)`: Invalid deposit amount
- `ERR-TRANSFER-OPERATION-FAILED (u1007)`: Transfer failed

## Usage Workflow

### For Event Organizers

1. Deposit funds into contract treasury
2. Create event with desired parameters
3. Authorize verifiers if needed
4. Monitor event progress
5. Deactivate event if necessary

### For Participants

1. Check in when event starts
2. Attend event for desired duration
3. Check out before event ends
4. Wait for verification
5. Claim rewards after event completion

### For Verifiers

1. Receive authorization from administrator
2. Verify legitimate participant attendance
3. Record verification on-chain

## Security Considerations

- Only contract administrator can create events and manage verifiers
- Verifiers cannot verify their own attendance
- Rewards can only be claimed once per event
- Treasury balance is checked before reward distribution
- Events can be deactivated to prevent abuse
- All critical operations emit verifiable on-chain records

## Block Time Assumptions

The contract assumes approximately 10 minutes per block for duration calculations. Actual block times may vary.