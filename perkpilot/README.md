# PerkPilot — Credit Card Perks, Wallet Optimizer & Points Hub

A local-first, mobile-ready Progressive Web App (PWA) built for your actual credit card portfolio, seeded from your Monarch accounts and 2026 transactions.

## Quick Start

```bash
cd perkpilot
python3 server.py
```

- **Desktop:** Open `http://localhost:8420`
- **Mobile PWA (iOS / Android):** Open `http://<your-mac-lan-ip>:8420` (shown in the **Wallet** tab) in Safari or Chrome and tap **Share → Add to Home Screen**.

## Key Features

1. **Expiring Statement Credits & Perks Tracker** — Auto-detects credits from Monarch transactions (such as Amex Gold Dunkin' & Dining credits, Uber Eats usage, Resy dining alerts, and Chase Travel credits) with 1-tap check-offs and partial dollar tracking.
2. **"Best Card to Use" Wallet Optimizer** — Ranks your cards by spending category or merchant (including network rules like Costco Visa-only) by either **Effective % Return (CPP)** or **Raw Multiplier**.
3. **Points Pool, Transfer Matrix & AwardWallet / Seats.aero** — Combines overlapping transferable balances across Amex MR, Chase UR, Capital One Miles, and Citi ThankYou Points per airline/hotel partner, supports **AwardWallet CSV/JSON** imports, and proxies live **Seats.aero Pro** award searches.
4. **Sign-Up Bonus (SUB) & Annual Fee ROI** — Tracks minimum spend deadlines (automatically excluding annual fees & product returns) and calculates net "Keep or Cancel" ROI per card.
