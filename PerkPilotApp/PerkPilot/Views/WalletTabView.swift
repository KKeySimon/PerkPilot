import SwiftUI

struct WalletTabView: View {
    @EnvironmentObject private var store: PerkPilotStore
    @State private var showAddCard = false
    @State private var showSimpleFINSheet = false

    private var totalCurrentBalance: Double {
        store.activeCards.reduce(0) { $0 + abs(min(0, $1.currentBalance)) }
    }

    private func categoryStyle(for cat: String) -> (icon: String, tint: Color) {
        let c = cat.lowercased()
        if c.contains("restaurant") || c.contains("cafe") || c.contains("alcohol") {
            return ("fork.knife", CopilotTheme.coral)
        }
        if c.contains("travel") || c.contains("taxi") || c.contains("car") {
            return ("airplane", CopilotTheme.lavender)
        }
        if c.contains("shopping") {
            return ("bag.fill", CopilotTheme.sky)
        }
        if c.contains("phone") || c.contains("util") || c.contains("sub") {
            return ("bolt.fill", CopilotTheme.amber)
        }
        return ("circle.grid.2x2.fill", CopilotTheme.mint)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // SimpleFIN Live Bank Connection Group (Copilot style)
                    VStack(alignment: .leading, spacing: 8) {
                        CopilotSectionHeader(
                            title: "Live Bank Sync",
                            trailing: store.isSimpleFINConnected ? "Connected" : "Setup"
                        )
                        CopilotGroup {
                            Button {
                                showSimpleFINSheet = true
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill((store.isSimpleFINConnected ? CopilotTheme.mint : CopilotTheme.sky).opacity(0.14))
                                            .frame(width: 34, height: 34)
                                        if store.isSyncingSimpleFIN {
                                            ProgressView()
                                                .controlSize(.small)
                                        } else {
                                            Image(systemName: store.isSimpleFINConnected ? "bolt.horizontal.circle.fill" : "link")
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(store.isSimpleFINConnected ? CopilotTheme.mint : CopilotTheme.sky)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("SimpleFIN Bridge")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(CopilotTheme.primaryText)
                                        Text(store.simpleFINStatusMessage ?? (store.isSimpleFINConnected ? "Pull down to sync balances & spend" : "Link Chase, Amex, CapOne, Citi, Discover & WF"))
                                            .font(.system(size: 11))
                                            .foregroundStyle(CopilotTheme.secondaryText)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Text(store.isSimpleFINConnected ? "Manage" : "Connect")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CopilotTheme.sky)

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(CopilotTheme.tertiaryText)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Copilot Credit Cards Account Group
                    VStack(alignment: .leading, spacing: 8) {
                        CopilotSectionHeader(
                            title: "Credit Cards",
                            trailing: Formatters.usd(totalCurrentBalance, decimals: 2)
                        )

                        CopilotGroup {
                            ForEach(Array(store.activeCards.enumerated()), id: \.element.id) { idx, card in
                                let stats = store.cardSpend2026(for: card)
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
                                        HStack(spacing: 5) {
                                            Text("\(card.issuer) \(card.last4.isEmpty || card.last4 == "APPL" ? "" : "··\(card.last4)")")
                                            if card.simpleFinAccountId != nil {
                                                Text("· Live")
                                                    .foregroundStyle(CopilotTheme.mint)
                                            }
                                        }
                                        .font(.system(size: 11))
                                        .foregroundStyle(CopilotTheme.secondaryText)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 2) {
                                        let bal = abs(min(0, card.currentBalance))
                                        Text(Formatters.usd(bal, decimals: 2))
                                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(bal == 0 ? CopilotTheme.secondaryText : CopilotTheme.primaryText)
                                        Text("\(Formatters.usd(stats.spend)) in '26")
                                            .font(.system(size: 11, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(CopilotTheme.secondaryText)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        store.removeCard(card)
                                    } label: {
                                        Label("Hide Card", systemImage: "eye.slash")
                                    }
                                }

                                if idx < store.activeCards.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 62)
                                }
                            }

                            if !store.isSimpleFINConnected, let fin = store.finicityExcluded, fin.hidden_account_count > 0 {
                                Divider().overlay(CopilotTheme.divider)
                                Button {
                                    showSimpleFINSheet = true
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "link.badge.plus")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(CopilotTheme.amber)
                                            .frame(width: 36)
                                        Text("\(fin.institutions.joined(separator: " & ")) hidden in Monarch")
                                            .font(.system(size: 12))
                                            .foregroundStyle(CopilotTheme.secondaryText)
                                        Spacer()
                                        Text("Sync via SimpleFIN")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(CopilotTheme.sky)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Copilot Transactions Feed
                    VStack(alignment: .leading, spacing: 8) {
                        CopilotSectionHeader(
                            title: "Recent Transactions",
                            trailing: store.isSimpleFINConnected ? "SimpleFIN" : "Monarch Seed"
                        )

                        CopilotGroup {
                            let recent = Array(store.transactions.prefix(25))
                            ForEach(Array(recent.enumerated()), id: \.element.id) { idx, tx in
                                let style = categoryStyle(for: tx.category)
                                let card = store.cards.first { $0.id == tx.userCardId }
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(tx.merchant.isEmpty ? "Card Charge" : tx.merchant)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundStyle(CopilotTheme.primaryText)
                                            .lineLimit(1)

                                        HStack(spacing: 6) {
                                            CategoryPill(label: tx.category, icon: style.icon, tint: style.tint)
                                            if let card {
                                                Text(MiniCardTag.shortLabel(for: card.nickname))
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(CopilotTheme.tertiaryText)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 3) {
                                        if tx.amount > 0 {
                                            Text("+\(Formatters.usd(tx.amount, decimals: 2))")
                                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.mint)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(CopilotTheme.mint.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                                        } else {
                                            Text(Formatters.usd(abs(tx.amount), decimals: 2))
                                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(CopilotTheme.primaryText)
                                        }

                                        Text(tx.date.dropFirst(5))
                                            .font(.system(size: 10, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(CopilotTheme.tertiaryText)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)

                                if idx < recent.count - 1 {
                                    Divider().overlay(CopilotTheme.divider).padding(.leading, 14)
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
            .navigationTitle("Accounts")
            .refreshable {
                await store.refreshIfConnected()
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        if store.isSimpleFINConnected {
                            Task { await store.syncSimpleFIN() }
                        } else {
                            showSimpleFINSheet = true
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    Button {
                        showAddCard = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddCard) {
                AddCardSheet()
            }
            .sheet(isPresented: $showSimpleFINSheet) {
                SimpleFINSetupSheet()
            }
        }
    }
}

struct SimpleFINSetupSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    @State private var tokenInput: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Direct On-Device Bank Sync")
                            .font(.headline)
                        Text("SimpleFIN Bridge connects directly from your iPhone or Mac to Chase, Amex, Capital One, Citi, Discover, and Wells Fargo. Your Access URL is stored exclusively in your Apple Keychain.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let bridgeURL = URL(string: "https://beta-bridge.simplefin.org") {
                            Link("Open SimpleFIN Bridge (beta-bridge.simplefin.org) ↗", destination: bridgeURL)
                                .font(.footnote.weight(.semibold))
                                .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if store.isSimpleFINConnected {
                    Section("Connection Status") {
                        HStack {
                            Label("Connected in Keychain", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(CopilotTheme.mint)
                            Spacer()
                            if store.isSyncingSimpleFIN {
                                ProgressView()
                            }
                        }
                        if let msg = store.simpleFINStatusMessage {
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(store.simpleFINWarnings, id: \.self) { warn in
                            Text(warn)
                                .font(.caption)
                                .foregroundStyle(CopilotTheme.amber)
                        }
                        Button("Refresh Accounts from SimpleFIN") {
                            Task { await store.syncSimpleFIN() }
                        }
                        .disabled(store.isSyncingSimpleFIN)
                    }

                    if !store.discoveredSimpleFINAccounts.isEmpty {
                        Section {
                            ForEach(store.discoveredSimpleFINAccounts) { acct in
                                let isSelected = store.selectedSimpleFinIds.contains(acct.id)
                                Toggle(isOn: Binding(
                                    get: { isSelected },
                                    set: { newValue in
                                        Task { await store.setSimpleFINAccountSelected(acct.id, isMine: newValue) }
                                    }
                                )) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(acct.name)
                                            .font(.subheadline.weight(.semibold))
                                        HStack(spacing: 5) {
                                            Text("\(acct.orgName)\(acct.last4.isEmpty ? "" : " ··\(acct.last4)") · \(Formatters.usd(abs(acct.balance), decimals: 2))")
                                            if acct.ownerHint == "primary" {
                                                Text("· Primary")
                                                    .foregroundStyle(CopilotTheme.mint)
                                            } else if acct.ownerHint == "household" {
                                                Text("· Household")
                                                    .foregroundStyle(CopilotTheme.amber)
                                            }
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    }
                                }
                                .tint(CopilotTheme.mint)
                            }
                        } header: {
                            Text("Your Cards (Toggle ON to Track)")
                        } footer: {
                            Text("Cards matching your configured last-4 digits are enabled automatically. Toggle ON any additional card that belongs to you.")
                        }
                    }

                    Section {
                        Button("Disconnect SimpleFIN", role: .destructive) {
                            store.disconnectSimpleFIN()
                        }
                    }
                } else {
                    Section("Paste Setup Token (or Access URL)") {
                        TextField("aHR0cHM6Ly9iZXRhLWJyaWRnZS5zaW1wbGVmaW4ub3Jn...", text: $tokenInput)
                            .font(.caption.monospaced())
                        if let msg = store.simpleFINStatusMessage {
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(CopilotTheme.coral)
                        }
                        Button {
                            Task {
                                let ok = await store.connectSimpleFIN(setupTokenOrAccessURL: tokenInput)
                                if ok { tokenInput = "" }
                            }
                        } label: {
                            HStack {
                                Text(store.isSyncingSimpleFIN ? "Claiming & Syncing..." : "Claim Token & Sync Cards")
                                if store.isSyncingSimpleFIN {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncingSimpleFIN)
                    }
                }
            }
            .navigationTitle("SimpleFIN Sync")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct AddCardSheet: View {
    @EnvironmentObject private var store: PerkPilotStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedCatalogId: String = "discover_it"
    @State private var last4: String = ""
    @State private var renewalDate: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Card") {
                    Picker("Select Card", selection: $selectedCatalogId) {
                        ForEach(CatalogData.sortedCatalogPresets) { preset in
                            Text("\(preset.name) (\(Formatters.usd(preset.annualFee)))")
                                .tag(preset.catalogId)
                        }
                    }
                }
                Section("Details") {
                    TextField("Last 4 Digits", text: $last4)
                    TextField("Renewal Date (YYYY-MM-DD)", text: $renewalDate)
                }
            }
            .navigationTitle("Add Card")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.addCard(catalogId: selectedCatalogId, last4: last4, renewalDate: renewalDate)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
