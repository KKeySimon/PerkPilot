import SwiftUI

struct PerksTabView: View {
    @EnvironmentObject private var store: PerkPilotStore
    @State private var selectedPerk: HydratedPerk? = nil
    @State private var showAddCard = false

    private var dueSoonPerks: [HydratedPerk] {
        store.hydratedPerks.filter { !$0.isUsed && !$0.isFutureAnniversary && $0.daysLeft <= 40 }
    }

    private var upcomingPerks: [HydratedPerk] {
        store.hydratedPerks.filter { !$0.isUsed && ($0.daysLeft > 40 || $0.isFutureAnniversary) }
    }

    private var claimedPerks: [HydratedPerk] {
        store.hydratedPerks.filter(\.isUsed)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    heroSummary

                    if !dueSoonPerks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CopilotSectionHeader(
                                title: "Due Before Year-End",
                                trailing: "\(Formatters.usd(store.expiringSoonTotalUSD)) left"
                            )
                            CopilotGroup {
                                ForEach(Array(dueSoonPerks.enumerated()), id: \.element.id) { idx, perk in
                                    CopilotPerkRow(perk: perk) {
                                        selectedPerk = perk
                                    }
                                    if idx < dueSoonPerks.count - 1 {
                                        Divider().overlay(CopilotTheme.divider).padding(.leading, 52)
                                    }
                                }
                            }
                        }
                    }

                    if !upcomingPerks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CopilotSectionHeader(
                                title: "Anniversary & Multi-Year",
                                trailing: "\(upcomingPerks.count)"
                            )
                            CopilotGroup {
                                ForEach(Array(upcomingPerks.enumerated()), id: \.element.id) { idx, perk in
                                    CopilotPerkRow(perk: perk) {
                                        selectedPerk = perk
                                    }
                                    if idx < upcomingPerks.count - 1 {
                                        Divider().overlay(CopilotTheme.divider).padding(.leading, 52)
                                    }
                                }
                            }
                        }
                    }

                    if !claimedPerks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CopilotSectionHeader(
                                title: "Claimed This Cycle",
                                trailing: Formatters.usd(claimedPerks.reduce(0) { $0 + $1.usedAmount })
                            )
                            CopilotGroup {
                                ForEach(Array(claimedPerks.enumerated()), id: \.element.id) { idx, perk in
                                    CopilotPerkRow(perk: perk) {
                                        selectedPerk = perk
                                    }
                                    if idx < claimedPerks.count - 1 {
                                        Divider().overlay(CopilotTheme.divider).padding(.leading, 52)
                                    }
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
            .navigationTitle("Perks")
            .refreshable {
                await store.refreshIfConnected()
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddCard = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
            }
            .sheet(item: $selectedPerk) { perk in
                PerkDetailSheet(perk: perk)
            }
            .sheet(isPresented: $showAddCard) {
                AddCardSheet()
            }
        }
    }

    private var heroSummary: some View {
        let claimed = store.captured2026USD
        let dueSoon = store.expiringSoonTotalUSD
        let totalPool = max(1.0, claimed + dueSoon)
        let claimedRatio = min(1.0, claimed / totalPool)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("LEFT TO CLAIM")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(CopilotTheme.secondaryText)
                    Text(Formatters.usd(dueSoon))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CopilotTheme.primaryText)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("2026 CLAIMED")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(CopilotTheme.secondaryText)
                    Text(Formatters.usd(claimed))
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CopilotTheme.mint)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(CopilotTheme.amber.opacity(0.28))
                    Capsule()
                        .fill(CopilotTheme.mint)
                        .frame(width: max(8, geo.size.width * claimedRatio))
                }
            }
            .frame(height: 8)

            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Circle().fill(CopilotTheme.mint).frame(width: 6, height: 6)
                    Text("Auto-matched from Monarch")
                }
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(CopilotTheme.amber).frame(width: 6, height: 6)
                    Text("Due Nov 30 & Dec 31")
                }
            }
            .font(.system(size: 11, weight: .medium))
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

struct CopilotPerkRow: View {
    @EnvironmentObject private var store: PerkPilotStore
    let perk: HydratedPerk
    let onSelect: () -> Void

    private var cleanTitle: String {
        perk.definition.title.replacingOccurrences(of: #"\s*\(\$[^)]+\)"#, with: "", options: .regularExpression)
    }

    private var barTint: Color {
        if perk.isUsed { return CopilotTheme.mint }
        if perk.daysLeft <= 7 { return CopilotTheme.coral }
        if perk.daysLeft <= 40 { return CopilotTheme.amber }
        return CopilotTheme.sky
    }

    private var dueLabel: String {
        if perk.isUsed { return perk.autoDetected ? "Synced" : "Done" }
        if perk.isFutureAnniversary { return "Yr 2" }
        if perk.daysLeft == 0 { return "Today" }
        if perk.daysLeft <= 40 { return "\(perk.daysLeft)d left" }
        return perk.expiresLabel
    }

    var body: some View {
        HStack(spacing: 13) {
            CheckRingButton(
                isChecked: perk.isUsed,
                progress: perk.progress,
                tint: barTint
            ) {
                let next = perk.isUsed ? 0.0 : perk.definition.amount
                store.setPerkUsedAmount(perk: perk, amount: next)
            }

            Button(action: onSelect) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(cleanTitle)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(perk.isUsed ? CopilotTheme.secondaryText : CopilotTheme.primaryText)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            MiniCardTag(card: perk.card)
                            if !perk.matchedSummary.isEmpty {
                                Text("· \(perk.matchedSummary)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(perk.autoDetected ? CopilotTheme.mint : CopilotTheme.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 5) {
                        HStack(spacing: 2) {
                            Text(Formatters.usd(perk.usedAmount))
                                .foregroundStyle(perk.isUsed ? CopilotTheme.mint : CopilotTheme.primaryText)
                            Text("/ \(Formatters.usd(perk.definition.amount))")
                                .foregroundStyle(CopilotTheme.secondaryText)
                        }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()

                        HStack(spacing: 6) {
                            Text(dueLabel)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(perk.daysLeft <= 7 && !perk.isUsed ? CopilotTheme.coral : CopilotTheme.secondaryText)
                            MicroProgressBar(progress: perk.progress, tint: barTint, width: 42)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
    }
}

struct PerkDetailSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    let perk: HydratedPerk
    @State private var amountStr: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(perk.definition.title)
                            .font(.headline)
                        MiniCardTag(card: perk.card)
                        Text(perk.definition.summary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                    .padding(.vertical, 4)
                }

                Section("Claimed Amount (\(perk.periodKey))") {
                    HStack {
                        Text("Used ($)")
                        Spacer()
                        TextField("0.00", text: $amountStr)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    Button(perk.isUsed ? "Reset to $0" : "Mark Full \(Formatters.usd(perk.definition.amount)) Used") {
                        let next = perk.isUsed ? 0.0 : perk.definition.amount
                        store.setPerkUsedAmount(perk: perk, amount: next)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Benefit Details")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.setPerkUsedAmount(perk: perk, amount: Double(amountStr) ?? perk.usedAmount)
                        dismiss()
                    }
                }
            }
            .onAppear {
                amountStr = String(format: "%.2f", perk.usedAmount)
            }
        }
        .presentationDetents([.medium])
    }
}
