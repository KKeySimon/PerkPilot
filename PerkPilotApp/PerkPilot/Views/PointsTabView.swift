import SwiftUI

struct PointsTabView: View {
    @EnvironmentObject private var store: PerkPilotStore
    @State private var partnerCategoryFilter: String = "all" // "all", "airline", "hotel"
    @State private var editingProgram: PointsProgramState? = nil
    @State private var selectedPartnerItem: TransferPartnerItem? = nil
    @State private var showSeatsSheet = false

    private var walletProgramKeys: Set<String> {
        Set(store.activeCards.map(\.pointsProgram))
    }

    private var visiblePrograms: [PointsProgramState] {
        store.pointsPrograms
            .filter { walletProgramKeys.contains($0.programKey) || store.programEarnedPoints($0) > 0 }
            .sorted { store.programEarnedUSD($0) > store.programEarnedUSD($1) }
    }

    private var filteredPartnerItems: [TransferPartnerItem] {
        store.transferPartnerItems.filter { item in
            partnerCategoryFilter == "all" || item.category == partnerCategoryFilter
        }
    }

    private func ratioColor(for program: String, inWallet: Bool) -> Color {
        guard inWallet else { return CopilotTheme.tertiaryText }
        switch program {
        case "amex_mr": return CopilotTheme.amber
        case "chase_ur": return CopilotTheme.sky
        case "cap1_miles": return Color(red: 0.08, green: 0.50, blue: 0.72)
        case "citi_typ": return CopilotTheme.mint
        case "wf_rewards": return CopilotTheme.coral
        case "bilt_pts": return CopilotTheme.lavender
        default: return CopilotTheme.primaryText
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    earnedVsPaidHero

                    // Per-Card Earned vs Paid Breakdown
                    VStack(alignment: .leading, spacing: 8) {
                        CopilotSectionHeader(
                            title: "Earned vs. Paid by Card",
                            trailing: "Earned / Net"
                        )
                        CopilotGroup {
                            ForEach(Array(store.activeCards.enumerated()), id: \.element.id) { idx, card in
                                let r = store.cardROI(for: card)
                                let earnedCard = r.captured + r.ptsUSD + r.subUSD
                                HStack(spacing: 12) {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(card.theme.gradient)
                                        .frame(width: 36, height: 24)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .strokeBorder(Color.black.opacity(0.12), lineWidth: 0.7)
                                        )

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(MiniCardTag.shortLabel(for: card.nickname))
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(CopilotTheme.primaryText)
                                        Text("Paid \(Formatters.usd(r.feePaid)) fee · \(Formatters.usd(r.spendPaid)) spend")
                                            .font(.system(size: 11))
                                            .monospacedDigit()
                                            .foregroundStyle(CopilotTheme.secondaryText)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("+\(Formatters.usd(earnedCard))")
                                            .font(.system(size: 15, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(CopilotTheme.mint)
                                        Text("\(r.netROI >= 0 ? "+" : "")\(Formatters.usd(r.netROI)) net")
                                            .font(.system(size: 11, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(r.netROI >= 0 ? CopilotTheme.secondaryText : CopilotTheme.coral)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)

                                if idx < store.activeCards.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 62)
                                }
                            }
                        }
                    }

                    // Points Earned by Program
                    VStack(alignment: .leading, spacing: 8) {
                        CopilotSectionHeader(title: "Points Earned So Far", trailing: "Tap for ¢/pt")
                        CopilotGroup {
                            ForEach(Array(visiblePrograms.enumerated()), id: \.element.id) { idx, prog in
                                let pts = store.programEarnedPoints(prog)
                                let usd = store.programEarnedUSD(prog)
                                Button {
                                    editingProgram = prog
                                } label: {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(prog.isTransferable ? CopilotTheme.sky : CopilotTheme.mint)
                                            .frame(width: 8, height: 8)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(prog.name)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(CopilotTheme.primaryText)
                                            Text("Valued at \(String(format: "%.2f¢", prog.cppValuation))/pt")
                                                .font(.system(size: 11))
                                                .foregroundStyle(CopilotTheme.secondaryText)
                                        }

                                        Spacer()

                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text("+\(Formatters.int(pts))")
                                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.primaryText)
                                            Text(Formatters.usd(usd))
                                                .font(.system(size: 11, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.mint)
                                        }
                                    }
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 13)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < visiblePrograms.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 35)
                                }
                            }
                        }
                    }

                    // Airline & Hotel Transfer Partner Ratios Reference List
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("AIRLINE & HOTEL TRANSFER RATIOS")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(0.7)
                                .foregroundStyle(CopilotTheme.secondaryText)
                            Spacer()
                            Button {
                                Task { await store.syncTransferPartnerRatios() }
                            } label: {
                                HStack(spacing: 4) {
                                    if store.isSyncingTransferRatios {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .font(.system(size: 10, weight: .semibold))
                                    }
                                    Text(store.transferRatiosSyncNote ?? "Sync Ratios")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundStyle(CopilotTheme.sky)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 4)

                        Picker("Partner Type", selection: $partnerCategoryFilter) {
                            Text("All (\(store.transferPartnerItems.count))").tag("all")
                            Text("Airlines").tag("airline")
                            Text("Hotels").tag("hotel")
                        }
                        .pickerStyle(.segmented)

                        CopilotGroup {
                            ForEach(Array(filteredPartnerItems.enumerated()), id: \.element.id) { idx, partner in
                                Button {
                                    selectedPartnerItem = partner
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 10) {
                                            Text(partner.code)
                                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                                .foregroundStyle(partner.category == "hotel" ? CopilotTheme.lavender : CopilotTheme.sky)
                                                .frame(width: 48, height: 26)
                                                .background(
                                                    (partner.category == "hotel" ? CopilotTheme.lavender : CopilotTheme.sky).opacity(0.11),
                                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                )

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(partner.name)
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundStyle(CopilotTheme.primaryText)
                                                    .lineLimit(1)
                                                HStack(spacing: 6) {
                                                    Text("\(partner.alliance) · \(partner.transferTime)")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(CopilotTheme.secondaryText)
                                                    if let bonus = partner.activeBonus, !bonus.isEmpty {
                                                        Text(bonus)
                                                            .font(.system(size: 10, weight: .bold))
                                                            .foregroundStyle(CopilotTheme.mint)
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 1)
                                                            .background(CopilotTheme.mint.opacity(0.12), in: Capsule())
                                                    }
                                                }
                                            }

                                            Spacer()

                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(CopilotTheme.tertiaryText)
                                        }

                                        // Inline Transfer Ratio Pills
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 6) {
                                                ForEach(partner.ratios) { r in
                                                    let inWallet = walletProgramKeys.contains(r.program)
                                                    let tint = ratioColor(for: r.program, inWallet: inWallet)
                                                    HStack(spacing: 4) {
                                                        Text(r.label)
                                                            .font(.system(size: 11, weight: .semibold))
                                                        Text(r.ratioText)
                                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                                            .monospacedDigit()
                                                    }
                                                    .foregroundStyle(tint)
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 4)
                                                    .background(
                                                        inWallet ? tint.opacity(0.11) : CopilotTheme.elevatedBg.opacity(0.7),
                                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    )
                                                }
                                            }
                                            .padding(.leading, 58)
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < filteredPartnerItems.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 72)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(CopilotTheme.canvas)
            .navigationTitle("Rewards")
            .refreshable {
                await store.refreshIfConnected()
                await store.syncTransferPartnerRatios()
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        store.includeWelcomeBonuses.toggle()
                    } label: {
                        Text(store.includeWelcomeBonuses ? "SUBs On" : "+ SUBs")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    Button {
                        showSeatsSheet = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }
            .sheet(item: $editingProgram) { prog in
                EditPointsSheet(program: prog)
            }
            .sheet(item: $selectedPartnerItem) { partner in
                PartnerRatioDetailSheet(partner: partner)
            }
            .sheet(isPresented: $showSeatsSheet) {
                SeatsSearchSheet()
            }
        }
    }

    private var earnedVsPaidHero: some View {
        let earned = store.totalEarnedSoFarUSD
        let feesPaid = store.totalAnnualFeesUSD
        let spendPaid = store.totalNetSpendPaidUSD
        let net = earned - feesPaid
        let totalBar = max(1.0, earned + feesPaid)
        let earnedRatio = min(1.0, earned / totalBar)
        let rebatePct = spendPaid > 0 ? (earned / spendPaid) * 100.0 : 0.0

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("EARNED SO FAR")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(CopilotTheme.secondaryText)
                    Text(Formatters.usd(earned))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CopilotTheme.mint)
                    Text("\(Formatters.usd(store.totalPointsValueUSD)) pts · \(Formatters.usd(store.captured2026USD)) credits")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(CopilotTheme.secondaryText)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text("FEES PAID SO FAR")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(CopilotTheme.secondaryText)
                    Text(Formatters.usd(feesPaid))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CopilotTheme.primaryText)
                    Text("\(net >= 0 ? "+" : "")\(Formatters.usd(net)) net")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(net >= 0 ? CopilotTheme.mint : CopilotTheme.coral)
                }
            }

            GeometryReader { geo in
                HStack(spacing: 4) {
                    Capsule()
                        .fill(CopilotTheme.mint)
                        .frame(width: max(12, (geo.size.width - 4) * earnedRatio))
                    Capsule()
                        .fill(CopilotTheme.coral.opacity(0.65))
                }
            }
            .frame(height: 8)

            HStack {
                Text("Card Spend Paid: \(Formatters.usd(spendPaid))")
                Spacer()
                Text(String(format: "%.1f%% avg return", rebatePct))
                    .foregroundStyle(CopilotTheme.mint)
            }
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(CopilotTheme.secondaryText)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(CopilotTheme.groupBg)
                .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.black.opacity(0.04), lineWidth: 0.8)
        )
    }
}

struct PartnerRatioDetailSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    let partner: TransferPartnerItem

    var body: some View {
        let walletKeys = Set(store.activeCards.map(\.pointsProgram))
        NavigationStack {
            List {
                Section("Transfer Ratios (\(partner.transferTime))") {
                    ForEach(partner.ratios) { r in
                        let inWallet = walletKeys.contains(r.program)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.label)
                                    .fontWeight(.semibold)
                                Text(inWallet ? "In your wallet" : "Not in wallet")
                                    .font(.caption2)
                                    .foregroundStyle(inWallet ? CopilotTheme.mint : .secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(r.ratioText)
                                    .font(.headline.monospacedDigit())
                                Text("1,000 → \(Formatters.int(Int((1000.0 * r.multiplier).rounded())))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }

                if let bonus = partner.activeBonus, !bonus.isEmpty {
                    Section("Active Transfer Bonus") {
                        Text(bonus)
                            .foregroundStyle(CopilotTheme.mint)
                            .fontWeight(.semibold)
                    }
                }

                Section("Best Use") {
                    Text(partner.sweetSpot)
                        .font(.footnote)
                }
            }
            .navigationTitle(partner.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct SeatsSearchSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    @State private var origin = "JFK"
    @State private var dest = "HND"
    @State private var apiKey = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Route") {
                    HStack {
                        TextField("Origin (JFK)", text: $origin)
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        TextField("Destination (HND)", text: $dest)
                    }
                    Button("Search Partner Award Space") {
                        store.seatsAeroApiKey = apiKey
                        store.saveToDisk()
                        Task { await store.searchSeatsAero(origin: origin, destination: dest) }
                    }
                }

                Section("Seats.aero Pro API Key") {
                    SecureField("Optional Partner-Authorization key", text: $apiKey)
                }

                if store.isSearchingSeats {
                    Section { ProgressView("Searching...") }
                } else if !store.seatsResults.isEmpty {
                    Section("Live Availability") {
                        ForEach(store.seatsResults.prefix(12)) { row in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text((row.Source ?? "").capitalized).font(.subheadline.weight(.semibold))
                                    Text(row.Date ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if row.JAvailable == true {
                                    Text("Biz · \(row.JMileageCost ?? "")")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(CopilotTheme.mint)
                                } else if row.YAvailable == true {
                                    Text("Econ · \(row.YMileageCost ?? "")")
                                        .font(.caption.monospacedDigit())
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Award Search")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { apiKey = store.seatsAeroApiKey }
        }
    }
}

struct EditPointsSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    let program: PointsProgramState
    @State private var cppStr: String = ""
    @State private var adjStr: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(program.name) {
                    HStack {
                        Text("Synced 2026 Spend Points")
                        Spacer()
                        Text("+\(Formatters.int(program.autoEarned2026))")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("Valuation (¢/pt)")
                        Spacer()
                        TextField("1.80", text: $cppStr)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("Bonus / Adjustment Pts")
                        Spacer()
                        TextField("0", text: $adjStr)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                }
            }
            .navigationTitle("Valuation & Bonus")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let adj = Int(adjStr) ?? 0
                        store.updatePoints(
                            programKey: program.programKey,
                            targetTotal: program.autoEarned2026 + adj,
                            cpp: Double(cppStr) ?? program.cppValuation
                        )
                        dismiss()
                    }
                }
            }
            .onAppear {
                cppStr = String(format: "%.2f", program.cppValuation)
                adjStr = "\(program.manualAdjustment)"
            }
        }
        .presentationDetents([.medium])
    }
}
