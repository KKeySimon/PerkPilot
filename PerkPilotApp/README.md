# PerkPilot — Native Xcode App (iOS & macOS SwiftUI)

Native multiplatform SwiftUI Xcode application for managing your credit card perks, statement credits, category multipliers, transferable points, Sign-Up Bonuses (SUBs), and Annual Fee ROI.

## Opening & Running in Xcode

1. Open `PerkPilot.xcodeproj` in Xcode:
   ```bash
   open PerkPilotApp/PerkPilot.xcodeproj
   ```
2. Select **My Mac**, an **iPhone Simulator**, or your **connected physical iPhone** in the top Xcode scheme toolbar.
   - To install onto your personal iPhone: open the **PerkPilot** target → **Signing & Capabilities** → select your Apple ID **Team** under Automatic Signing, then press **⌘R**.
3. Press **⌘R** (`Product → Run`) to build and launch!

## Architecture

- `PerkPilot/PerkPilotApp.swift` — SwiftUI app entry point
- `PerkPilot/Models/Models.swift` — Typed Swift models & metallic card themes
- `PerkPilot/Models/CatalogData.swift` — Built-in US card perks catalog, merchant hints & airline/hotel transfer matrix
- `PerkPilot/Models/PerkPilotStore.swift` — `@Observable` store with on-device JSON persistence, bundled Monarch sync engine, AwardWallet CSV importer, and async `URLSession` Seats.aero Partner API search
- `PerkPilot/Views/` — Five native SwiftUI tabs (`PerksTabView`, `OptimizerTabView`, `PointsTabView`, `RoiSubTabView`, `WalletTabView`)
- `PerkPilot/Resources/monarch_snapshot.json` — Pre-bundled demo snapshot of sample credit cards and transactions so the app works immediately offline on iPhone or Mac
