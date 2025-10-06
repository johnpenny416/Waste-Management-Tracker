# 🗑️ Waste Management Tracker

A blockchain-based waste tracking system that monitors waste items from producer to final disposal using oracle integration.

## 🌟 Features

- 📦 **Waste Item Creation**: Producers can register new waste items with type, weight, and initial location
- 🔄 **Status Tracking**: Real-time status updates throughout the waste lifecycle
- 📍 **Location Monitoring**: Track waste movement from origin to disposal
- 👥 **Oracle Integration**: Authorized oracles can update waste status and location
- 📊 **Producer Statistics**: Track total waste, active items, and completion rates
- 📜 **Complete History**: Full audit trail of all waste item updates

## 🚀 Getting Started

### Prerequisites

- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
clarinet new waste-tracker-project
cd waste-tracker-project
```

Copy the contract code into `contracts/waste-tracker.clar`

### Testing

```bash
clarinet console
```

## 📋 Usage

### For Contract Owner

#### Add Oracle
```clarity
(contract-call? .waste-tracker add-oracle 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

#### Remove Oracle
```clarity
(contract-call? .waste-tracker remove-oracle 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### For Producers

#### Create Waste Item
```clarity
(contract-call? .waste-tracker create-waste-item "plastic" u100 "Factory A - Building 1")
```

#### Update Status (if authorized)
```clarity
(contract-call? .waste-tracker update-waste-status u1 "collected" "Waste Collection Center")
```

### For Oracles

#### Transfer Waste
```clarity
(contract-call? .waste-tracker transfer-waste u1 "Transport Truck #123")
```

#### Mark as Collected
```clarity
(contract-call? .waste-tracker mark-collected u1 "Regional Collection Hub")
```

#### Mark as Processed
```clarity
(contract-call? .waste-tracker mark-processed u1 "Processing Plant Alpha")
```

#### Mark as Disposed
```clarity
(contract-call? .waste-tracker mark-disposed u1 "Landfill Site Beta")
```

## 🔍 Read Functions

### Get Waste Item Details
```clarity
(contract-call? .waste-tracker get-waste-item u1)
```

### Get Waste History
```clarity
(contract-call? .waste-tracker get-waste-history u1 u1)
```

### Get Producer Statistics
```clarity
(contract-call? .waste-tracker get-producer-stats 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Check Oracle Status
```clarity
(contract-call? .waste-tracker is-oracle 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## 📊 Waste Lifecycle States

1. **created** - Initial state when waste item is registered
2. **collected** - Waste has been collected from producer
3. **in-transit** - Waste is being transported
4. **processed** - Waste has been processed at facility
5. **disposed** - Final state when waste reaches landfill

## 🏗️ Architecture

- **Smart Contract**: Manages waste items, status updates, and oracle permissions
- **Oracle System**: Authorized entities that can update waste status and location
- **Producer Interface**: Allows waste generators to create and track items
- **History Tracking**: Complete audit trail with timestamps and locations

## 🔐 Security Features

- Owner-only oracle management
- Authorization checks for status updates
- Input validation for waste states
- Immutable history records

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly
5. Submit a pull request

## 📄 License

MIT License - see LICENSE file for details
```

**Git Commit Message:**
```
feat: implement waste management tracker MVP with oracle integration
```

**GitHub Pull Request Title:**
```
🗑️ Add Waste Management Tracker MVP - Oracle-based waste lifecycle monitoring
```

**GitHub Pull Request Description:**
```
## Summary
Implements a complete waste management tracking system as a Clarity smart contract that monitors waste items from producer to final disposal using oracle integration.

## What's Added
- ✅ Waste item creation and lifecycle management
- ✅ Oracle authorization system for trusted updates
- ✅ Complete status tracking (created → collected → in-transit → processed → disposed)
- ✅ Location monitoring throughout waste journey
- ✅ Producer statistics and analytics
- ✅ Immutable history tracking with full audit trail
- ✅ Authorization controls and input validation

## Key Features
- 📦 Producers can register waste items with type, weight, and location
- 🔄 Oracles can update waste status and location in real-time
- 📊 Automatic producer statistics calculation
- 📜 Complete history preservation for compliance
