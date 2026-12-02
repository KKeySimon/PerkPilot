# PerkPilot — Credit Card Perks, Wallet Optimizer & Points Hub

Multiplatform personal finance & rewards toolkit featuring both a **native SwiftUI iOS/macOS app (`PerkPilotApp/`)** and a **Python + PWA companion (`perkpilot/`)**.

## Highlights
- **Statement Credits & Perks Tracker**: Tracks monthly, quarterly, semi-annual, and annual card credits with auto-detection from synced transactions and 1-tap check-offs.
- **"Best Card to Use" Wallet Optimizer**: Ranks cards by spending category or merchant using either **Effective % Return (CPP)** or **Raw Multiplier**.
- **Transferable Points & Award Search**: Aggregates Amex MR, Chase UR, Capital One Miles, and Citi ThankYou balances across airline/hotel transfer partners, tracks active transfer bonuses, and integrates **Seats.aero** Partner API award searches.
- **SimpleFIN & Monarch Sync**: Supports live **SimpleFIN Bridge** bank syncing (stored in Keychain on iOS/macOS) alongside offline demo snapshot support (`monarch_snapshot.json` ships with synthetic demo data).
- **Sign-Up Bonus (SUB) & Annual Fee ROI**: Tracks minimum-spend progress and calculates net "Keep or Cancel" ROI per card.

## Structure
- `PerkPilotApp/` — Native SwiftUI iOS & macOS Xcode project (`PerkPilot.xcodeproj`)
- `perkpilot/` — Lightweight Python backend (`server.py`) & installable mobile PWA (`static/`)
