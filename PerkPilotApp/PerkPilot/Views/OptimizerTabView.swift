import SwiftUI

struct OptimizerTabView: View {
    @EnvironmentObject private var store: PerkPilotStore
    @State private var searchQuery: String = ""
    @State private var useEffectiveReturn: Bool = true
    @State private var inspectingCategory: SpendCategory? = nil

    private var matchedHint: MerchantHint? {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        return CatalogData.merchantHints.first { hint in
            hint.keywords.contains { kw in q.contains(kw) || kw.contains(q) }
        }
    }

    private var visibleCategories: [SpendCategory] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return CatalogData.spendCategories }
        if let hint = matchedHint {
            return CatalogData.spendCategories.filter { $0.key == hint.categoryKey }
        }
        return CatalogData.spendCategories.filter {
            $0.label.lowercased().contains(q) || $0.detail.lowercased().contains(q)
        }
    }

    struct RankedEntry: Identifiable {
        let card: UserCard
        let mult: Double
        let cpp: Double
        let unit: String
        var id: UUID { card.id }
        var effectivePct: Double { mult * cpp }
        var accepted: Bool { mult > 0 }
    }

    private func ranked(for categoryKey: String) -> [RankedEntry] {
        store.activeCards.map { c in
            let m = CatalogData.cards[c.catalogId]?.multipliers[categoryKey] ?? 1.0
            let prog = store.pointsPrograms.first { $0.programKey == c.pointsProgram }
            return RankedEntry(card: c, mult: m, cpp: prog?.cppValuation ?? 1.0, unit: prog?.shortName ?? "Pts")
        }
        .sorted { a, b in
            if a.accepted != b.accepted { return a.accepted }
            if useEffectiveReturn {
                return a.effectivePct != b.effectivePct ? a.effectivePct > b.effectivePct : a.mult > b.mult
            }
            return a.mult != b.mult ? a.mult > b.mult : a.effectivePct > b.effectivePct
        }
    }

    private func tint(for key: String) -> Color {
        switch key {
        case "dining": return CopilotTheme.coral
        case "groceries", "online_grocery": return CopilotTheme.mint
        case "amazon": return CopilotTheme.sky
        case "flights_direct", "hotels_direct", "portal_travel": return CopilotTheme.lavender
        case "gas_ev", "transit_rideshare": return CopilotTheme.amber
        default: return CopilotTheme.sky
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Mode", selection: $useEffectiveReturn) {
                        Text("Effective Return (%)").tag(true)
                        Text("Point Multiplier (x)").tag(false)
                    }
                    .pickerStyle(.segmented)

                    if let hint = matchedHint {
                        Text(hint.tip)
                            .font(.system(size: 13))
                            .foregroundStyle(CopilotTheme.secondaryText)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(CopilotTheme.groupBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        CopilotSectionHeader(
                            title: "Best Card By Category",
                            trailing: useEffectiveReturn ? "Est. Return" : "Multiplier"
                        )

                        CopilotGroup {
                            ForEach(Array(visibleCategories.enumerated()), id: \.element.id) { idx, cat in
                                let top = ranked(for: cat.key).first
                                Button {
                                    inspectingCategory = cat
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(tint(for: cat.key).opacity(0.15))
                                                .frame(width: 34, height: 34)
                                            Image(systemName: cat.sfSymbol)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(tint(for: cat.key))
                                        }

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(cat.label)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(CopilotTheme.primaryText)
                                            if let top {
                                                MiniCardTag(card: top.card)
                                            }
                                        }

                                        Spacer()

                                        if let top {
                                            VStack(alignment: .trailing, spacing: 2) {
                                                Text(useEffectiveReturn
                                                     ? String(format: "%.1f%%", top.effectivePct)
                                                     : String(format: "%.1fx", top.mult).replacingOccurrences(of: ".0x", with: "x"))
                                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                                    .monospacedDigit()
                                                    .foregroundStyle(CopilotTheme.mint)
                                                Text(useEffectiveReturn
                                                     ? "\(String(format: "%.1fx", top.mult).replacingOccurrences(of: ".0x", with: "x")) \(top.unit)"
                                                     : String(format: "%.1f%% val", top.effectivePct))
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(CopilotTheme.secondaryText)
                                            }
                                        }

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(CopilotTheme.tertiaryText)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < visibleCategories.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 60)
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
            .navigationTitle("Categories")
            .searchable(text: $searchQuery, prompt: "Store or category (Costco, Dunkin', Uber...)")
            .sheet(item: $inspectingCategory) { cat in
                CategoryComparisonSheet(category: cat, entries: ranked(for: cat.key))
            }
        }
    }
}

struct CategoryComparisonSheet: View {
    @Environment(\.dismiss) private var dismiss
    let category: SpendCategory
    let entries: [OptimizerTabView.RankedEntry]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(category.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("All Cards Ranked") {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { idx, item in
                        HStack {
                            Text("\(idx + 1)")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 20, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(MiniCardTag.shortLabel(for: item.card.nickname))
                                    .font(.subheadline.weight(.semibold))
                                Text(item.card.network)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if item.accepted {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(String(format: "%.1f%%", item.effectivePct))
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundStyle(idx == 0 ? CopilotTheme.mint : .primary)
                                    Text("\(String(format: "%.1fx", item.mult).replacingOccurrences(of: ".0x", with: "x")) \(item.unit)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Text("Not accepted")
                                    .font(.caption)
                                    .foregroundStyle(CopilotTheme.coral)
                            }
                        }
                    }
                }
            }
            .navigationTitle(category.label)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
