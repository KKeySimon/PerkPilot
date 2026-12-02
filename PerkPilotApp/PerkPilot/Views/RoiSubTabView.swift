import SwiftUI

struct RoiSubTabView: View {
    @EnvironmentObject private var store: PerkPilotStore
    @State private var showSubSheet = false
    @State private var inspectingCard: UserCard? = nil

    private var activeSubs: [SUBTracker] {
        store.subTrackers.filter { !$0.isCompleted }
    }

    private var completedSubs: [SUBTracker] {
        store.subTrackers.filter(\.isCompleted)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Active Welcome Bonuses
                    if !activeSubs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CopilotSectionHeader(title: "Active Spend Goals", trailing: nil)

                            ForEach(activeSubs) { sub in
                                if let card = store.activeCards.first(where: { $0.id == sub.userCardId }) {
                                    VStack(alignment: .leading, spacing: 12) {
                                        HStack {
                                            MiniCardTag(card: card)
                                            Spacer()
                                            Text("By \(sub.deadlineDate)")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(CopilotTheme.secondaryText)
                                        }

                                        HStack(alignment: .lastTextBaseline) {
                                            Text(Formatters.usd(sub.currentSpend))
                                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.primaryText)
                                            Text("paid of \(Formatters.usd(sub.targetSpend))")
                                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                                .foregroundStyle(CopilotTheme.secondaryText)
                                            Spacer()
                                            Text("\(Formatters.int(sub.bonusAmount)) \(sub.bonusUnit)")
                                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                                .foregroundStyle(CopilotTheme.amber)
                                        }

                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(CopilotTheme.trackBg)
                                                Capsule()
                                                    .fill(CopilotTheme.amber)
                                                    .frame(width: max(8, geo.size.width * sub.progress))
                                            }
                                        }
                                        .frame(height: 7)

                                        HStack {
                                            Text("\(Formatters.usd(sub.remainingSpend)) remaining")
                                            Spacer()
                                            Text("Excludes annual fees & returns")
                                        }
                                        .font(.system(size: 11))
                                        .foregroundStyle(CopilotTheme.secondaryText)
                                    }
                                    .padding(16)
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
                        }
                    }

                    // Earned vs Fee Paid Scorecard
                    VStack(alignment: .leading, spacing: 8) {
                        let net = store.portfolioNetROI
                        CopilotSectionHeader(
                            title: "Earned vs. Fee Paid",
                            trailing: (net >= 0 ? "+" : "") + Formatters.usd(net) + " net"
                        )

                        CopilotGroup {
                            ForEach(Array(store.activeCards.enumerated()), id: \.element.id) { idx, card in
                                let roi = store.cardROI(for: card)
                                let earned = roi.captured + roi.ptsUSD + roi.subUSD
                                Button {
                                    inspectingCard = card
                                } label: {
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(MiniCardTag.shortLabel(for: card.nickname))
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(CopilotTheme.primaryText)
                                            Text("Earned \(Formatters.usd(earned)) · Paid \(Formatters.usd(roi.feePaid)) fee")
                                                .font(.system(size: 11))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.secondaryText)
                                        }

                                        Spacer()

                                        VStack(alignment: .trailing, spacing: 3) {
                                            Text((roi.netROI >= 0 ? "+" : "") + Formatters.usd(roi.netROI))
                                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(roi.netROI >= 0 ? CopilotTheme.mint : CopilotTheme.coral)
                                            Text(roi.verdict)
                                                .font(.system(size: 11))
                                                .foregroundStyle(CopilotTheme.secondaryText)
                                        }

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(CopilotTheme.tertiaryText)
                                    }
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 13)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < store.activeCards.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 15)
                                }
                            }
                        }
                    }

                    // Completed Bonuses
                    if !completedSubs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CopilotSectionHeader(title: "Welcome Bonuses Earned in 2026", trailing: "\(completedSubs.count)")
                            CopilotGroup {
                                ForEach(Array(completedSubs.enumerated()), id: \.element.id) { idx, sub in
                                    if let card = store.activeCards.first(where: { $0.id == sub.userCardId }) {
                                        HStack {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(CopilotTheme.mint)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(MiniCardTag.shortLabel(for: card.nickname))
                                                    .font(.system(size: 14, weight: .medium))
                                                Text("\(Formatters.usd(sub.currentSpend)) paid")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(CopilotTheme.secondaryText)
                                            }
                                            Spacer()
                                            Text("+\(Formatters.int(sub.bonusAmount)) \(sub.bonusUnit)")
                                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.mint)
                                        }
                                        .padding(.horizontal, 15)
                                        .padding(.vertical, 12)

                                        if idx < completedSubs.count - 1 {
                                            Divider().overlay(CopilotTheme.divider).padding(.leading, 42)
                                        }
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
            .navigationTitle("Goals")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSubSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showSubSheet) {
                EditSUBSheet()
            }
            .sheet(item: $inspectingCard) { card in
                CardROIBreakdownSheet(card: card)
            }
        }
    }
}

struct CardROIBreakdownSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    let card: UserCard

    var body: some View {
        let roi = store.cardROI(for: card)
        NavigationStack {
            List {
                Section("Earned So Far (2026)") {
                    HStack {
                        Text("Statement Credits Claimed")
                        Spacer()
                        Text("+\(Formatters.usd(roi.captured))").foregroundStyle(CopilotTheme.mint).monospacedDigit()
                    }
                    HStack {
                        Text("Spend Points (\(Formatters.int(roi.ptsCount)))")
                        Spacer()
                        Text("+\(Formatters.usd(roi.ptsUSD))").foregroundStyle(CopilotTheme.sky).monospacedDigit()
                    }
                    if roi.subUSD > 0 {
                        HStack {
                            Text("Welcome Bonus")
                            Spacer()
                            Text("+\(Formatters.usd(roi.subUSD))").foregroundStyle(CopilotTheme.mint).monospacedDigit()
                        }
                    }
                }

                Section("Paid So Far (2026)") {
                    HStack {
                        Text("Annual Fee Paid")
                        Spacer()
                        Text("-\(Formatters.usd(roi.feePaid))").foregroundStyle(CopilotTheme.coral).monospacedDigit()
                    }
                    HStack {
                        Text("Net Card Spend Paid")
                        Spacer()
                        Text(Formatters.usd(roi.spendPaid)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    HStack {
                        Text("Net Return vs. Fee").fontWeight(.semibold)
                        Spacer()
                        Text((roi.netROI >= 0 ? "+" : "") + Formatters.usd(roi.netROI))
                            .fontWeight(.bold)
                            .foregroundStyle(roi.netROI >= 0 ? CopilotTheme.mint : CopilotTheme.coral)
                            .monospacedDigit()
                    }
                }

                if roi.softUSD > 0 {
                    Section("Included Card Protections (Not Counted Above)") {
                        ForEach(CatalogData.cards[card.catalogId]?.softPerks ?? []) { sp in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sp.title).font(.subheadline)
                                Text(sp.note).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(MiniCardTag.shortLabel(for: card.nickname))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct EditSUBSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedCardId: UUID? = nil
    @State private var bonusAmt: String = "90000"
    @State private var bonusUnit: String = "Amex MR"
    @State private var targetSpend: String = "8000"
    @State private var deadlineDate: String = "2027-04-20"
    @State private var manualAdj: String = "0"

    var body: some View {
        NavigationStack {
            Form {
                Section("Welcome Offer") {
                    Picker("Card", selection: $selectedCardId) {
                        ForEach(store.activeCards) { card in
                            Text(MiniCardTag.shortLabel(for: card.nickname)).tag(Optional(card.id))
                        }
                    }
                    TextField("Bonus Points", text: $bonusAmt)
                    TextField("Currency (e.g. Amex MR)", text: $bonusUnit)
                    TextField("Minimum Spend ($)", text: $targetSpend)
                    TextField("Deadline (YYYY-MM-DD)", text: $deadlineDate)
                    TextField("Manual Spend Adjustment ($)", text: $manualAdj)
                }
            }
            .navigationTitle("Spend Goal")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let cid = selectedCardId ?? store.activeCards.first?.id {
                            store.upsertSUB(
                                cardId: cid,
                                bonusAmount: Int(bonusAmt) ?? 60000,
                                bonusUnit: bonusUnit,
                                targetSpend: Double(targetSpend) ?? 4000,
                                deadlineDate: deadlineDate,
                                manualAdj: Double(manualAdj) ?? 0
                            )
                        }
                        dismiss()
                    }
                }
            }
            .onAppear { selectedCardId = store.activeCards.first?.id }
        }
    }
}
