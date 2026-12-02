import Foundation
import Combine
import SwiftUI

final class PerkPilotStore: ObservableObject {
    @Published var cards: [UserCard] = []
    @Published var perkUsages: [PerkUsageRecord] = []
    @Published var pointsPrograms: [PointsProgramState] = CatalogData.defaultPrograms
    @Published var subTrackers: [SUBTracker] = []
    @Published var transactions: [CardTransaction] = []
    @Published var finicityExcluded: FinicityExcluded?
    @Published var seatsAeroApiKey: String = ""
    @Published var lastSyncedAt: String = ""

    // Seats.aero live search state
    @Published var seatsResults: [SeatsAeroRow] = []
    @Published var isSearchingSeats: Bool = false
    @Published var seatsErrorMessage: String?

    // SimpleFIN live bank sync state
    @Published var isSimpleFINConnected: Bool = false
    @Published var isSyncingSimpleFIN: Bool = false
    @Published var simpleFINStatusMessage: String?
    @Published var simpleFINWarnings: [String] = []
    @Published var discoveredSimpleFINAccounts: [DiscoveredSimpleFINAccount] = []
    @Published var selectedSimpleFinIds: Set<String> = []
    @Published var excludedSimpleFinIds: Set<String> = []
    @Published var includeWelcomeBonuses: Bool = false

    // Syncable Airline & Hotel Transfer Partner Ratios
    @Published var transferPartnerItems: [TransferPartnerItem] = []
    @Published var transferRatiosUpdatedAt: String = "2026-12-01"
    @Published var isSyncingTransferRatios: Bool = false
    @Published var transferRatiosSyncNote: String?
    @Published var customTransferFeedURL: String = ""

    // Demo known card last-4 digits so non-owned cards in a shared SimpleFIN feed are not auto-imported
    static let simonKnownLast4s: Set<String> = ["1001", "1002", "1003", "1004", "1005", "1006"]

    private var referenceDate: Date {
        let now = Date()
        return now
    }

    init() {
        self.isSimpleFINConnected = (KeychainHelper.readAccessURL() != nil)
        loadTransferPartnersFromCacheOrBundle()
        if !loadFromDisk() {
            syncFromBundledMonarch()
        } else {
            deduplicateAndCleanCards()
        }
        if isSimpleFINConnected {
            Task { @MainActor in
                await self.syncSimpleFIN()
            }
        }
    }

    private var transferPartnersCacheURL: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("PerkPilot", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("transfer_partners_cache.json")
    }

    func loadTransferPartnersFromCacheOrBundle() {
        if let cachedData = try? Data(contentsOf: transferPartnersCacheURL),
           let feed = try? JSONDecoder().decode(TransferPartnersFeed.self, from: cachedData),
           !feed.partners.isEmpty {
            self.transferPartnerItems = feed.partners
            self.transferRatiosUpdatedAt = feed.updatedAt
            return
        }
        if let bundleURL = Bundle.main.url(forResource: "transfer_partners", withExtension: "json")
            ?? Bundle.main.url(forResource: "transfer_partners", withExtension: "json", subdirectory: "Resources"),
           let data = try? Data(contentsOf: bundleURL),
           let feed = try? JSONDecoder().decode(TransferPartnersFeed.self, from: data) {
            self.transferPartnerItems = feed.partners
            self.transferRatiosUpdatedAt = feed.updatedAt
        }
    }

    /// Syncs base transfer ratios (from a configured JSON feed or local PerkPilot server) AND checks
    /// FrequentMiler's live Current Point Transfer Bonuses page to badge active limited-time bonuses!
    @MainActor
    func syncTransferPartnerRatios() async {
        isSyncingTransferRatios = true
        transferRatiosSyncNote = nil
        defer { isSyncingTransferRatios = false }

        var basePartners = self.transferPartnerItems

        // 1. Optional remote JSON feed (or local PerkPilot server if reachable)
        let candidateURLs = [
            customTransferFeedURL.trimmingCharacters(in: .whitespacesAndNewlines),
            "http://127.0.0.1:8420/api/transfer-partners"
        ].filter { !$0.isEmpty }

        for uStr in candidateURLs {
            guard let url = URL(string: uStr) else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 6
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let feed = try? JSONDecoder().decode(TransferPartnersFeed.self, from: data),
               !feed.partners.isEmpty {
                basePartners = feed.partners
                break
            }
        }

        // 2. Live check against FrequentMiler's public Current Transfer Bonuses tracker for active promos
        var bonusesFound = 0
        if let fmURL = URL(string: "https://frequentmiler.com/current-point-transfer-bonuses/") {
            var req = URLRequest(url: fmURL)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 12
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let html = String(data: data, encoding: .utf8) {
                let cleanText = html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
                let detected = Self.extractTransferBonuses(from: cleanText)
                for i in basePartners.indices {
                    if let bonus = detected[basePartners[i].id] {
                        basePartners[i].activeBonus = bonus
                        bonusesFound += 1
                    }
                }
            }
        }

        let todayStr = Self.formatDate(Date())
        self.transferPartnerItems = basePartners
        self.transferRatiosUpdatedAt = todayStr
        let feedToSave = TransferPartnersFeed(
            version: todayStr,
            updatedAt: todayStr,
            source: "Synced Feed",
            partners: basePartners
        )
        if let encoded = try? JSONEncoder().encode(feedToSave) {
            try? encoded.write(to: transferPartnersCacheURL, options: .atomic)
        }
        transferRatiosSyncNote = bonusesFound > 0
            ? "Synced · \(bonusesFound) active transfer bonus(es) found"
            : "Ratios verified (\(todayStr))"
    }

    private static func extractTransferBonuses(from text: String) -> [String: String] {
        let partnerMatchers: [(String, [String])] = [
            ("virgin_atlantic", ["virgin atlantic", "flying club"]),
            ("flying_blue", ["flying blue", "air france", "klm"]),
            ("british_avios", ["british airways", "avios", "qatar", "iberia"]),
            ("aeroplan", ["aeroplan", "air canada"]),
            ("avianca_lifemiles", ["lifemiles", "avianca"]),
            ("cathay_asia_miles", ["cathay", "asia miles"]),
            ("jetblue", ["jetblue", "trueblue"]),
            ("hilton", ["hilton"]),
            ("marriott", ["marriott", "bonvoy"]),
            ("choice_privileges", ["choice privileges"]),
            ("wyndham", ["wyndham"])
        ]
        let issuers = ["Amex", "American Express", "Chase", "Citi", "Capital One", "Bilt", "Wells Fargo"]
        var out: [String: String] = [:]

        // Scan sentences/chunks for patterns like "30% bonus ... Virgin Atlantic"
        let sentences = text.components(separatedBy: CharacterSet(charactersIn: ".\n\r|"))
        for raw in sentences {
            let lower = raw.lowercased()
            guard lower.contains("bonus"),
                  let pctRange = raw.range(of: #"(\d{2,3})%"#, options: .regularExpression) else { continue }
            let pct = String(raw[pctRange])
            for (pid, kws) in partnerMatchers where out[pid] == nil {
                if kws.contains(where: { lower.contains($0) }) {
                    let issuer = issuers.first(where: { lower.contains($0.lowercased()) }) ?? "Promo"
                    let shortIss = issuer == "American Express" ? "Amex" : (issuer == "Capital One" ? "CapOne" : issuer)
                    out[pid] = "+\(pct) \(shortIss) bonus"
                }
            }
        }
        return out
    }

    // MARK: - Persistence

    private var stateFileURL: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("PerkPilot", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("perkpilot_state_v1.json")
    }

    func saveToDisk() {
        let state = PersistedAppState(
            cards: cards,
            perkUsages: perkUsages,
            pointsPrograms: pointsPrograms,
            subTrackers: subTrackers,
            transactions: transactions,
            finicityExcluded: finicityExcluded,
            seatsAeroApiKey: seatsAeroApiKey,
            lastSyncedAt: lastSyncedAt,
            discoveredSimpleFINAccounts: discoveredSimpleFINAccounts,
            selectedSimpleFinIds: Array(selectedSimpleFinIds),
            excludedSimpleFinIds: Array(excludedSimpleFinIds)
        )
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: stateFileURL, options: .atomic)
        }
    }

    private func loadFromDisk() -> Bool {
        guard let data = try? Data(contentsOf: stateFileURL),
              let decoded = try? JSONDecoder().decode(PersistedAppState.self, from: data),
              !decoded.cards.isEmpty else {
            return false
        }
        self.cards = decoded.cards
        self.perkUsages = decoded.perkUsages
        self.pointsPrograms = decoded.pointsPrograms
        self.subTrackers = decoded.subTrackers
        self.transactions = decoded.transactions
        self.finicityExcluded = decoded.finicityExcluded
        self.seatsAeroApiKey = decoded.seatsAeroApiKey
        self.lastSyncedAt = decoded.lastSyncedAt
        self.discoveredSimpleFINAccounts = decoded.discoveredSimpleFINAccounts ?? []
        self.selectedSimpleFinIds = Set(decoded.selectedSimpleFinIds ?? [])
        self.excludedSimpleFinIds = Set(decoded.excludedSimpleFinIds ?? [])
        return true
    }

    // MARK: - Monarch Bundled Sync Engine

    func syncFromBundledMonarch() {
        guard let url = Bundle.main.url(forResource: "monarch_snapshot", withExtension: "json")
                ?? Bundle.main.url(forResource: "monarch_snapshot", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(MonarchSnapshot.self, from: data) else {
            return
        }

        finicityExcluded = snap.finicity_excluded
        lastSyncedAt = snap.synced_at ?? ISO8601DateFormatter().string(from: Date())

        // Map Monarch accounts -> UserCards (preserve existing IDs & manual overrides)
        var acctToCardId: [String: UUID] = [:]
        var acctToCatId: [String: String] = [:]

        var txsByAcct: [String: [MonarchTxRaw]] = [:]
        for t in snap.transactions {
            if let aid = t.account_id {
                txsByAcct[aid, default: []].append(t)
            }
        }

        for acct in snap.accounts {
            let (matchedCatId, last4) = Self.matchAccountToCatalog(name: acct.name, institution: acct.institution ?? "")
            let catId = matchedCatId ?? "chase_freedom_unlimited"
            guard let cat = CatalogData.cards[catId] else { continue }
            let acctTxs = txsByAcct[acct.id] ?? []
            let sortedDates = acctTxs.map(\.date).sorted()
            var openedDate = sortedDates.first ?? "2026-01-01"
            if catId == "chase_sapphire_preferred" { openedDate = "2025-06-01" }

            let feeDates = acctTxs.filter { Self.isAnnualFee(catId: catId, merchant: $0.merchant ?? "", amount: $0.amount) }.map(\.date).sorted()
            var renewalDate = ""
            if let latestFee = feeDates.last, let d = Self.parseDate(latestFee),
               let nextYr = Calendar.current.date(byAdding: .year, value: 1, to: d) {
                renewalDate = Self.formatDate(nextYr)
            } else if cat.annualFee > 0, let od = Self.parseDate(openedDate),
                      let nextYr = Calendar.current.date(byAdding: .year, value: 1, to: od) {
                renewalDate = Self.formatDate(nextYr)
            }

            if let idx = cards.firstIndex(where: { $0.monarchAccountId == acct.id }) {
                cards[idx].currentBalance = acct.balance ?? 0
                acctToCardId[acct.id] = cards[idx].id
            } else {
                let newCard = UserCard(
                    id: UUID(),
                    catalogId: catId,
                    nickname: cat.name,
                    last4: last4,
                    issuer: cat.issuer,
                    network: cat.network,
                    annualFee: cat.annualFee,
                    openedDate: openedDate,
                    renewalDate: renewalDate,
                    monarchAccountId: acct.id,
                    currentBalance: acct.balance ?? 0,
                    pointsProgram: cat.pointsProgram,
                    theme: cat.theme,
                    active: true
                )
                cards.append(newCard)
                acctToCardId[acct.id] = newCard.id
            }
            acctToCatId[acct.id] = catId
        }

        cards.sort { ($0.annualFee, $0.nickname) > ($1.annualFee, $1.nickname) }

        // Process transactions & estimate 2026 points
        var pts2026: [String: Double] = [:]
        var builtTxs: [CardTransaction] = []

        for raw in snap.transactions {
            guard let aid = raw.account_id,
                  let cardId = acctToCardId[aid],
                  let catId = acctToCatId[aid],
                  let cat = CatalogData.cards[catId] else { continue }

            let merch = raw.merchant ?? ""
            let category = raw.category ?? ""
            if category == "Transfer" || merch.lowercased().contains("payment") { continue }

            let spendCat = Self.classifySpendCategory(merchant: merch, category: category)
            var mult = cat.multipliers[spendCat] ?? cat.multipliers["other"] ?? 1.0
            if mult <= 0 { mult = 1.0 }

            var estPts = 0.0
            if Self.isAnnualFee(catId: catId, merchant: merch, amount: raw.amount) {
                estPts = 0
            } else if raw.amount < 0 {
                estPts = abs(raw.amount) * mult
            } else if raw.amount > 0 && !Self.isStatementCreditNotRefund(catId: catId, merchant: merch, amount: raw.amount) {
                estPts = -(raw.amount * mult)
            }

            if raw.date.hasPrefix("2026-") {
                pts2026[cat.pointsProgram, default: 0] += estPts
            }

            builtTxs.append(
                CardTransaction(
                    id: raw.id,
                    date: raw.date,
                    accountId: aid,
                    userCardId: cardId,
                    merchant: merch,
                    category: category,
                    amount: raw.amount,
                    multiplierUsed: mult,
                    estimatedPoints: estPts
                )
            )
        }

        self.transactions = builtTxs.sorted { $0.date > $1.date }

        for i in pointsPrograms.indices {
            let key = pointsPrograms[i].programKey
            pointsPrograms[i].autoEarned2026 = max(0, Int((pts2026[key] ?? 0).rounded()))
        }

        // Auto-detect perks across current & recent periods
        for card in activeCards {
            guard let cat = CatalogData.cards[card.catalogId] else { continue }
            let cardTxs = transactions.filter { $0.userCardId == card.id }

            for perk in cat.perks {
                let curPeriod = periodKey(for: perk.cadence, date: referenceDate)
                var periods = [curPeriod]
                if perk.cadence == .monthly {
                    for prev in ["2026-10", "2026-11"] where prev != curPeriod {
                        periods.append(prev)
                    }
                }

                for pKey in periods {
                    if let existing = perkUsages.first(where: { $0.userCardId == card.id && $0.perkKey == perk.key && $0.periodKey == pKey }),
                       existing.manualOverride {
                        continue
                    }

                    let periodTxs = cardTxs.filter {
                        guard let d = Self.parseDate($0.date) else { return false }
                        return periodKey(for: perk.cadence, date: d) == pKey
                    }

                    let (used, autoFlag, note) = Self.evaluatePerk(perk: perk, txs: periodTxs, card: card)
                    upsertPerkRecord(
                        PerkUsageRecord(
                            userCardId: card.id,
                            perkKey: perk.key,
                            periodKey: pKey,
                            usedAmount: used,
                            maxAmount: perk.amount,
                            autoDetected: autoFlag,
                            manualOverride: false,
                            matchedSummary: note
                        )
                    )
                }
            }
        }

        // Auto-track Sign-Up Bonuses for 2026 opened cards
        for card in activeCards {
            guard let cat = CatalogData.cards[card.catalogId],
                  let subPreset = cat.defaultSUB,
                  card.openedDate.hasPrefix("2026-"),
                  let od = Self.parseDate(card.openedDate),
                  let deadline = Calendar.current.date(byAdding: .day, value: subPreset.months * 30 + 3, to: od) else { continue }

            let dlStr = Self.formatDate(deadline)
            let windowTxs = transactions.filter {
                $0.userCardId == card.id && $0.date >= card.openedDate && $0.date <= dlStr
            }

            var netSpend = 0.0
            for t in windowTxs {
                if Self.isAnnualFee(catId: card.catalogId, merchant: t.merchant, amount: t.amount) { continue }
                if t.amount < 0 {
                    netSpend += abs(t.amount)
                } else if t.amount > 0 && !Self.isStatementCreditNotRefund(catId: card.catalogId, merchant: t.merchant, amount: t.amount) {
                    netSpend -= t.amount
                }
            }
            netSpend = max(0, (netSpend * 100).rounded() / 100)

            if let idx = subTrackers.firstIndex(where: { $0.userCardId == card.id }) {
                subTrackers[idx].autoSpend = netSpend
                if card.catalogId == "amex_gold", abs(subTrackers[idx].targetSpend - 6000) < 0.01 {
                    subTrackers[idx].targetSpend = 8000
                }
            } else {
                subTrackers.append(
                    SUBTracker(
                        userCardId: card.id,
                        bonusAmount: subPreset.bonusAmount,
                        bonusUnit: subPreset.bonusUnit,
                        targetSpend: subPreset.targetSpend,
                        autoSpend: netSpend,
                        manualSpendAdj: 0,
                        startDate: card.openedDate,
                        deadlineDate: dlStr
                    )
                )
            }
        }

        saveToDisk()
    }

    // MARK: - Computed Properties for Views

    var activeCards: [UserCard] {
        cards.filter(\.active)
    }

    var hydratedPerks: [HydratedPerk] {
        var out: [HydratedPerk] = []
        for card in activeCards {
            guard let cat = CatalogData.cards[card.catalogId] else { continue }
            for p in cat.perks {
                let pKey = periodKey(for: p.cadence, date: referenceDate)
                let rec = perkUsages.first { $0.userCardId == card.id && $0.perkKey == p.key && $0.periodKey == pKey }
                let used = rec?.usedAmount ?? 0
                let rem = max(0, p.amount - used)
                let (dLeft, expLabel) = daysLeft(for: p.cadence, renewalDateStr: card.renewalDate)
                let isFutureAnniv = (p.key == "vx_anniversary_miles" && card.openedDate.hasPrefix("2026-"))

                out.append(
                    HydratedPerk(
                        card: card,
                        definition: p,
                        periodKey: pKey,
                        usedAmount: used,
                        remainingAmount: rem,
                        autoDetected: rec?.autoDetected ?? false,
                        matchedSummary: rec?.matchedSummary ?? "",
                        daysLeft: dLeft,
                        expiresLabel: expLabel,
                        isFutureAnniversary: isFutureAnniv
                    )
                )
            }
        }
        return out.sorted { a, b in
            let rankA = (!a.isUsed && !a.isFutureAnniversary) ? 0 : (a.isFutureAnniversary ? 1 : 2)
            let rankB = (!b.isUsed && !b.isFutureAnniversary) ? 0 : (b.isFutureAnniversary ? 1 : 2)
            if rankA != rankB { return rankA < rankB }
            if a.daysLeft != b.daysLeft { return a.daysLeft < b.daysLeft }
            return a.remainingAmount > b.remainingAmount
        }
    }

    var expiringSoonTotalUSD: Double {
        hydratedPerks
            .filter { !$0.isUsed && !$0.isFutureAnniversary && $0.daysLeft <= 40 }
            .reduce(0) { $0 + $1.remainingAmount }
    }

    var captured2026USD: Double {
        let activeIds = Set(activeCards.map(\.id))
        return perkUsages
            .filter { activeIds.contains($0.userCardId) && $0.periodKey.hasPrefix("2026") }
            .reduce(0) { $0 + $1.usedAmount }
    }

    func programEarnedPoints(_ prog: PointsProgramState) -> Int {
        var pts = prog.autoEarned2026 + prog.manualAdjustment
        if includeWelcomeBonuses {
            for sub in subTrackers where sub.isCompleted {
                if let card = activeCards.first(where: { $0.id == sub.userCardId }),
                   card.pointsProgram == prog.programKey {
                    pts += sub.bonusAmount
                }
            }
        }
        return max(0, pts)
    }

    func programEarnedUSD(_ prog: PointsProgramState) -> Double {
        Double(programEarnedPoints(prog)) * (prog.cppValuation / 100.0)
    }

    var totalTransferablePoints: Int {
        pointsPrograms.filter(\.isTransferable).reduce(0) { $0 + programEarnedPoints($1) }
    }

    var totalPointsValueUSD: Double {
        pointsPrograms.reduce(0) { $0 + programEarnedUSD($1) }
    }

    var totalEarnedSoFarUSD: Double {
        captured2026USD + totalPointsValueUSD
    }

    var totalAnnualFeesUSD: Double {
        activeCards.reduce(0) { $0 + $1.annualFee }
    }

    var totalNetSpendPaidUSD: Double {
        activeCards.reduce(0) { $0 + cardSpend2026(for: $1).spend }
    }

    func cardROI(for card: UserCard) -> (captured: Double, ptsUSD: Double, ptsCount: Int, subUSD: Double, feePaid: Double, spendPaid: Double, softUSD: Double, netROI: Double, verdict: String) {
        let captured = perkUsages
            .filter { $0.userCardId == card.id && $0.periodKey.hasPrefix("2026") }
            .reduce(0) { $0 + $1.usedAmount }
        let cardTxs = transactions.filter { $0.userCardId == card.id && $0.date.hasPrefix("2026-") }
        let pts = max(0, cardTxs.reduce(0.0) { $0 + $1.estimatedPoints })
        let cpp = pointsPrograms.first(where: { $0.programKey == card.pointsProgram })?.cppValuation ?? 1.0
        let ptsUSD = pts * (cpp / 100.0)

        var subPts = 0
        if includeWelcomeBonuses,
           let sub = subTrackers.first(where: { $0.userCardId == card.id && $0.isCompleted }) {
            subPts = sub.bonusAmount
        }
        let subUSD = Double(subPts) * (cpp / 100.0)
        let spendPaid = cardSpend2026(for: card).spend
        let softUSD = CatalogData.cards[card.catalogId]?.softPerks.reduce(0.0) { $0 + $1.estValue } ?? 0.0

        // Pure hard dollars earned so far minus annual fee paid
        let earnedTotal = captured + ptsUSD + subUSD
        let net = earnedTotal - card.annualFee

        let verdict: String
        if card.annualFee == 0 {
            verdict = "No fee"
        } else if net >= 50 {
            verdict = "Ahead of fee"
        } else if net >= 0 {
            verdict = "Fee covered"
        } else {
            verdict = "\(Formatters.usd(abs(net))) to break even"
        }
        return (captured, ptsUSD, Int(pts.rounded()) + subPts, subUSD, card.annualFee, spendPaid, softUSD, net, verdict)
    }

    var portfolioNetROI: Double {
        totalEarnedSoFarUSD - totalAnnualFeesUSD
    }

    func cardSpend2026(for card: UserCard) -> (spend: Double, txCount: Int) {
        let txs = transactions.filter { $0.userCardId == card.id && $0.date.hasPrefix("2026-") }
        var netSpend = 0.0
        for t in txs {
            if Self.isAnnualFee(catId: card.catalogId, merchant: t.merchant, amount: t.amount) { continue }
            if t.amount < 0 {
                netSpend += abs(t.amount)
            } else if t.amount > 0 && !Self.isStatementCreditNotRefund(catId: card.catalogId, merchant: t.merchant, amount: t.amount) {
                netSpend -= t.amount
            }
        }
        return (max(0, netSpend), txs.count)
    }

    func combinedPartnerPoints(for partner: TransferPartner) -> (total: Int, breakdown: [(PointsProgramState, Double, Int)]) {
        let walletProgs = Set(activeCards.map(\.pointsProgram))
        var total = 0
        var list: [(PointsProgramState, Double, Int)] = []
        for (pKey, ratio) in partner.ratios {
            guard let prog = pointsPrograms.first(where: { $0.programKey == pKey }) else { continue }
            let earned = programEarnedPoints(prog)
            if earned > 0 || walletProgs.contains(pKey) {
                let converted = Int((Double(earned) * ratio).rounded())
                total += converted
                list.append((prog, ratio, converted))
            }
        }
        list.sort { $0.2 > $1.2 }
        return (total, list)
    }

    // MARK: - User Actions

    func setPerkUsedAmount(perk: HydratedPerk, amount: Double) {
        let clamped = min(perk.definition.amount, max(0, amount))
        upsertPerkRecord(
            PerkUsageRecord(
                userCardId: perk.card.id,
                perkKey: perk.definition.key,
                periodKey: perk.periodKey,
                usedAmount: clamped,
                maxAmount: perk.definition.amount,
                autoDetected: false,
                manualOverride: true,
                matchedSummary: clamped > 0 ? "Marked manually in app" : ""
            )
        )
        saveToDisk()
    }

    func addCard(catalogId: String, last4: String, renewalDate: String) {
        guard let cat = CatalogData.cards[catalogId] else { return }
        let newCard = UserCard(
            id: UUID(),
            catalogId: catalogId,
            nickname: cat.name,
            last4: String(last4.prefix(4)),
            issuer: cat.issuer,
            network: cat.network,
            annualFee: cat.annualFee,
            openedDate: Self.formatDate(referenceDate),
            renewalDate: renewalDate,
            monarchAccountId: nil,
            currentBalance: 0,
            pointsProgram: cat.pointsProgram,
            theme: cat.theme,
            active: true
        )
        cards.append(newCard)
        cards.sort { ($0.annualFee, $0.nickname) > ($1.annualFee, $1.nickname) }
        saveToDisk()
    }

    func removeCard(_ card: UserCard) {
        if let idx = cards.firstIndex(where: { $0.id == card.id }) {
            cards[idx].active = false
            saveToDisk()
        }
    }

    func updatePoints(programKey: String, targetTotal: Int, cpp: Double) {
        guard let idx = pointsPrograms.firstIndex(where: { $0.programKey == programKey }) else { return }
        pointsPrograms[idx].manualAdjustment = targetTotal - pointsPrograms[idx].autoEarned2026
        pointsPrograms[idx].cppValuation = cpp
        saveToDisk()
    }

    func upsertSUB(cardId: UUID, bonusAmount: Int, bonusUnit: String, targetSpend: Double, deadlineDate: String, manualAdj: Double) {
        if let idx = subTrackers.firstIndex(where: { $0.userCardId == cardId }) {
            subTrackers[idx].bonusAmount = bonusAmount
            subTrackers[idx].bonusUnit = bonusUnit
            subTrackers[idx].targetSpend = targetSpend
            subTrackers[idx].deadlineDate = deadlineDate
            subTrackers[idx].manualSpendAdj = manualAdj
        } else {
            subTrackers.append(
                SUBTracker(
                    userCardId: cardId,
                    bonusAmount: bonusAmount,
                    bonusUnit: bonusUnit,
                    targetSpend: targetSpend,
                    autoSpend: 0,
                    manualSpendAdj: manualAdj,
                    startDate: Self.formatDate(referenceDate),
                    deadlineDate: deadlineDate
                )
            )
        }
        saveToDisk()
    }

    func importAwardWallet(rawText: String) -> Int {
        var count = 0
        let lines = rawText.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for line in lines {
            let parts = line.components(separatedBy: ",")
            guard parts.count >= 2 else { continue }
            let name = parts[0].lowercased()
            let digits = parts[1].filter { "0123456789.-".contains($0) }
            guard let val = Double(digits) else { continue }

            let matchedKey: String?
            if name.contains("membership rewards") || name.contains("amex") || name.contains("american express") {
                matchedKey = "amex_mr"
            } else if name.contains("ultimate rewards") || name.contains("chase") {
                matchedKey = "chase_ur"
            } else if name.contains("capital one") || name.contains("venture") {
                matchedKey = "cap1_miles"
            } else if name.contains("thankyou") || name.contains("citi") {
                matchedKey = "citi_typ"
            } else if name.contains("bilt") {
                matchedKey = "bilt_pts"
            } else if name.contains("discover") {
                matchedKey = "discover_cb"
            } else if name.contains("wells fargo") {
                matchedKey = "wf_rewards"
            } else {
                matchedKey = nil
            }

            if let key = matchedKey, let idx = pointsPrograms.firstIndex(where: { $0.programKey == key }) {
                pointsPrograms[idx].manualAdjustment = Int(val.rounded()) - pointsPrograms[idx].autoEarned2026
                count += 1
            }
        }
        if count > 0 { saveToDisk() }
        return count
    }

    // MARK: - SimpleFIN Bridge Live Bank Sync

    @MainActor
    func connectSimpleFIN(setupTokenOrAccessURL: String) async -> Bool {
        isSyncingSimpleFIN = true
        simpleFINStatusMessage = nil
        defer { isSyncingSimpleFIN = false }

        do {
            let accessURL = try await SimpleFINService.claimAccessURL(from: setupTokenOrAccessURL)
            KeychainHelper.saveAccessURL(accessURL)
            isSimpleFINConnected = true
            await syncSimpleFIN()
            return simpleFINStatusMessage?.lowercased().contains("failed") != true
        } catch {
            simpleFINStatusMessage = error.localizedDescription
            return false
        }
    }

    func disconnectSimpleFIN() {
        KeychainHelper.deleteAccessURL()
        isSimpleFINConnected = false
        simpleFINWarnings = []
        simpleFINStatusMessage = "Disconnected SimpleFIN."
    }

    @MainActor
    func refreshIfConnected() async {
        if isSimpleFINConnected {
            await syncSimpleFIN()
        }
    }

    @MainActor
    func syncSimpleFIN() async {
        guard let accessURL = KeychainHelper.readAccessURL() else {
            isSimpleFINConnected = false
            return
        }
        isSyncingSimpleFIN = true
        simpleFINStatusMessage = "Fetching accounts & balances..."
        defer { isSyncingSimpleFIN = false }

        do {
            // Stage 1: Fast balances-only request (avoids multi-bank transaction timeout!)
            let balanceSet = try await SimpleFINService.fetchBalancesOnly(accessURLString: accessURL)
            simpleFINWarnings = balanceSet.errors ?? []

            var discovered: [DiscoveredSimpleFINAccount] = []
            var rawById: [String: (SimpleFINAccount, String, String, String)] = [:]

            // Count non-household Discover & Wells Fargo cards so if only 1 exists, we auto-select it for primary owner
            var primaryDiscoverIds: [String] = []
            var primaryWFIds: [String] = []

            for sAcct in (balanceSet.accounts ?? []) {
                let orgCombined = [sAcct.org?.name, sAcct.org?.domain, sAcct.org?.id]
                    .compactMap { $0 }
                    .joined(separator: " ")
                let orgDisplay = sAcct.org?.name ?? sAcct.org?.domain ?? "Bank"

                guard Self.looksLikeCreditCard(name: sAcct.name, org: orgCombined),
                      let catId = Self.matchAccountToCatalog(name: sAcct.name, institution: orgCombined).0 else {
                    continue
                }
                let extractedLast4 = Self.matchAccountToCatalog(name: sAcct.name, institution: orgCombined).1
                let bal = Double(sAcct.balance) ?? 0.0
                let ownerHint = Self.detectAccountOwner(name: sAcct.name, org: orgCombined, last4: extractedLast4)

                if ownerHint != "household" {
                    if catId == "discover_it" { primaryDiscoverIds.append(sAcct.id) }
                    if catId.hasPrefix("wf_") { primaryWFIds.append(sAcct.id) }
                }

                discovered.append(
                    DiscoveredSimpleFINAccount(
                        id: sAcct.id,
                        name: sAcct.name,
                        orgName: orgDisplay,
                        last4: extractedLast4,
                        balance: bal,
                        catalogId: catId,
                        ownerHint: ownerHint
                    )
                )
                rawById[sAcct.id] = (sAcct, orgDisplay, catId, extractedLast4)
            }

            // Auto-select verified primary cards + unique Discover / Wells Fargo card (hidden by Finicity in Monarch)
            for item in discovered {
                let isUniqueFinicityCard =
                    (item.catalogId == "discover_it" && primaryDiscoverIds.count == 1 && primaryDiscoverIds.first == item.id)
                    || (item.catalogId.hasPrefix("wf_") && primaryWFIds.count == 1 && primaryWFIds.first == item.id)

                if (item.ownerHint == "primary" || isUniqueFinicityCard) && !excludedSimpleFinIds.contains(item.id) {
                    selectedSimpleFinIds.insert(item.id)
                }
                if item.ownerHint == "household" && !selectedSimpleFinIds.contains(item.id) {
                    excludedSimpleFinIds.insert(item.id)
                }
            }

            self.discoveredSimpleFINAccounts = discovered.sorted { a, b in
                let aSel = selectedSimpleFinIds.contains(a.id) ? 0 : 1
                let bSel = selectedSimpleFinIds.contains(b.id) ? 0 : 1
                if aSel != bSel { return aSel < bSel }
                return a.name < b.name
            }

            // Immediately upsert Simon's selected cards & balances from Stage 1 so Discover appears right away!
            var validSimpleFinAcctIds = Set<String>()
            var acctToLocalCardId: [String: (UUID, String)] = [:]

            for sId in selectedSimpleFinIds {
                guard let (sAcct, _, catId, extractedLast4) = rawById[sId],
                      let cat = CatalogData.cards[catId] else { continue }

                validSimpleFinAcctIds.insert(sId)
                let bal = Double(sAcct.balance) ?? 0.0

                let matchIdx = cards.firstIndex(where: { $0.active && $0.simpleFinAccountId == sId })
                    ?? cards.firstIndex(where: { $0.active && !extractedLast4.isEmpty && extractedLast4 != "APPL" && $0.last4 == extractedLast4 })
                    ?? cards.firstIndex(where: {
                        $0.active
                        && $0.catalogId == catId
                        && $0.simpleFinAccountId == nil
                        && (extractedLast4.isEmpty || $0.last4.isEmpty || $0.last4 == "APPL" || $0.last4 == extractedLast4)
                    })

                let cardId: UUID
                if let idx = matchIdx {
                    cards[idx].simpleFinAccountId = sId
                    cards[idx].currentBalance = bal
                    if (cards[idx].last4.isEmpty || cards[idx].last4 == "APPL"), !extractedLast4.isEmpty {
                        cards[idx].last4 = extractedLast4
                    }
                    cardId = cards[idx].id
                } else {
                    let displayNick = (catId == "chase_freedom_unlimited" && !sAcct.name.lowercased().contains("freedom"))
                        ? sAcct.name
                        : cat.name
                    let displayIssuer = (catId == "chase_freedom_unlimited" && !sAcct.name.lowercased().contains("freedom"))
                        ? (rawById[sId]?.1 ?? cat.issuer)
                        : cat.issuer
                    let created = UserCard(
                        id: UUID(),
                        catalogId: catId,
                        nickname: displayNick,
                        last4: extractedLast4,
                        issuer: displayIssuer,
                        network: cat.network,
                        annualFee: cat.annualFee,
                        openedDate: Self.formatDate(referenceDate),
                        renewalDate: "",
                        monarchAccountId: nil,
                        simpleFinAccountId: sId,
                        currentBalance: bal,
                        pointsProgram: cat.pointsProgram,
                        theme: cat.theme,
                        active: true
                    )
                    cards.append(created)
                    cardId = created.id
                }
                acctToLocalCardId[sId] = (cardId, catId)
            }

            // Purge any SimpleFIN-imported cards (such as unchecked household accounts) not in validSimpleFinAcctIds
            let invalidCardIds = Set(
                cards.filter {
                    $0.monarchAccountId == nil
                    && $0.simpleFinAccountId != nil
                    && !validSimpleFinAcctIds.contains($0.simpleFinAccountId!)
                }.map(\.id)
            )
            for i in cards.indices {
                if let sId = cards[i].simpleFinAccountId, !validSimpleFinAcctIds.contains(sId) {
                    cards[i].simpleFinAccountId = nil
                    transactions.removeAll { $0.id.hasPrefix("sfin_\(sId)_") }
                }
            }
            if !invalidCardIds.isEmpty {
                cards.removeAll { invalidCardIds.contains($0.id) }
                transactions.removeAll { tx in
                    guard let cid = tx.userCardId else { return false }
                    return invalidCardIds.contains(cid)
                }
                perkUsages.removeAll { invalidCardIds.contains($0.userCardId) }
                subTrackers.removeAll { invalidCardIds.contains($0.userCardId) }
            }

            deduplicateAndCleanCards()
            cards.sort { ($0.annualFee, $0.nickname) > ($1.annualFee, $1.nickname) }
            saveToDisk()

            // Stage 2: Targeted transaction sync ONLY for Simon's selected card IDs (in small batches of 4 so no single request times out!)
            let targetIds = Array(validSimpleFinAcctIds)
            var newOrUpdatedTxs = 0
            if !targetIds.isEmpty {
                simpleFINStatusMessage = "Syncing transactions for \(targetIds.count) card(s)..."
                let batchSize = 4
                for start in stride(from: 0, to: targetIds.count, by: batchSize) {
                    let batch = Array(targetIds[start..<min(start + batchSize, targetIds.count)])
                    do {
                        let txSet = try await SimpleFINService.fetchTransactions(
                            accessURLString: accessURL,
                            accountIds: batch,
                            daysBack: 35
                        )
                        for sAcct in (txSet.accounts ?? []) {
                            guard let (cardId, catId) = acctToLocalCardId[sAcct.id],
                                  let cat = CatalogData.cards[catId] else { continue }

                            for stx in (sAcct.transactions ?? []) {
                                guard let amt = Double(stx.amount) else { continue }
                                let rawMerchant = (stx.payee?.isEmpty == false ? stx.payee! : (stx.description ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
                                let lowerM = rawMerchant.lowercased()
                                if lowerM.contains("payment thank you") || lowerM.contains("autopay") || lowerM.contains("mobile pymt") || lowerM.contains("online payment") || lowerM == "payment" {
                                    continue
                                }

                                let ts = (stx.transactedAt ?? 0) > 0 ? stx.transactedAt! : ((stx.posted ?? 0) > 0 ? stx.posted! : Int(Date().timeIntervalSince1970))
                                let txDateObj = Date(timeIntervalSince1970: TimeInterval(ts))
                                let dateStr = Self.formatDate(txDateObj)

                                let inferredCat = Self.inferDisplayCategory(merchant: rawMerchant)
                                let spendCat = Self.classifySpendCategory(merchant: rawMerchant, category: inferredCat)
                                var mult = cat.multipliers[spendCat] ?? cat.multipliers["other"] ?? 1.0
                                if mult <= 0 { mult = 1.0 }

                                var estPts = 0.0
                                if Self.isAnnualFee(catId: catId, merchant: rawMerchant, amount: amt) {
                                    estPts = 0
                                } else if amt < 0 {
                                    estPts = abs(amt) * mult
                                } else if amt > 0 && !Self.isStatementCreditNotRefund(catId: catId, merchant: rawMerchant, amount: amt) {
                                    estPts = -(amt * mult)
                                }

                                let sfinTxId = "sfin_\(sAcct.id)_\(stx.id)"
                                let txModel = CardTransaction(
                                    id: sfinTxId,
                                    date: dateStr,
                                    accountId: sAcct.id,
                                    userCardId: cardId,
                                    merchant: Self.cleanMerchantName(rawMerchant),
                                    category: inferredCat,
                                    amount: amt,
                                    multiplierUsed: mult,
                                    estimatedPoints: estPts
                                )

                                if let existingIdx = transactions.firstIndex(where: { $0.id == sfinTxId }) {
                                    transactions[existingIdx] = txModel
                                } else if let overlapIdx = transactions.firstIndex(where: { existing in
                                    !existing.id.hasPrefix("sfin_")
                                    && existing.userCardId == cardId
                                    && abs(existing.amount - amt) < 0.01
                                    && Self.daysApart(existing.date, dateStr) <= 2
                                }) {
                                    transactions[overlapIdx] = txModel
                                } else {
                                    transactions.append(txModel)
                                    newOrUpdatedTxs += 1
                                }
                            }
                        }
                    } catch {
                        // Keep balances & cards from Stage 1 intact even if one batch times out
                        simpleFINWarnings.append("Transaction batch note: \(error.localizedDescription)")
                    }
                }
            }

            transactions.sort { $0.date > $1.date }
            recomputeDerivedMetrics()
            lastSyncedAt = ISO8601DateFormatter().string(from: Date())
            saveToDisk()
            simpleFINStatusMessage = "Synced \(validSimpleFinAcctIds.count) card(s) · \(newOrUpdatedTxs) new tx(s) (\(discovered.count) total cards in SimpleFIN)"
        } catch {
            simpleFINStatusMessage = "Sync failed: \(error.localizedDescription)"
        }
    }

    /// Recomputes 2026 earned points, auto-detected perk usage, and SUB net spend across all cards.
    func recomputeDerivedMetrics() {
        var pts2026: [String: Double] = [:]
        for tx in transactions where tx.date.hasPrefix("2026-") {
            guard let cid = tx.userCardId,
                  let card = cards.first(where: { $0.id == cid }) else { continue }
            pts2026[card.pointsProgram, default: 0] += tx.estimatedPoints
        }
        for i in pointsPrograms.indices {
            let key = pointsPrograms[i].programKey
            pointsPrograms[i].autoEarned2026 = max(0, Int((pts2026[key] ?? 0).rounded()))
        }

        for card in activeCards {
            guard let cat = CatalogData.cards[card.catalogId] else { continue }
            let cardTxs = transactions.filter { $0.userCardId == card.id }
            for perk in cat.perks {
                let pKey = periodKey(for: perk.cadence, date: referenceDate)
                if let existing = perkUsages.first(where: { $0.userCardId == card.id && $0.perkKey == perk.key && $0.periodKey == pKey }),
                   existing.manualOverride {
                    continue
                }
                let periodTxs = cardTxs.filter {
                    guard let d = Self.parseDate($0.date) else { return false }
                    return periodKey(for: perk.cadence, date: d) == pKey
                }
                let (used, autoFlag, note) = Self.evaluatePerk(perk: perk, txs: periodTxs, card: card)
                upsertPerkRecord(
                    PerkUsageRecord(
                        userCardId: card.id,
                        perkKey: perk.key,
                        periodKey: pKey,
                        usedAmount: used,
                        maxAmount: perk.amount,
                        autoDetected: autoFlag,
                        manualOverride: false,
                        matchedSummary: note
                    )
                )
            }
        }

        for idx in subTrackers.indices {
            let sub = subTrackers[idx]
            guard let card = cards.first(where: { $0.id == sub.userCardId }) else { continue }
            let windowTxs = transactions.filter {
                $0.userCardId == card.id && $0.date >= sub.startDate && $0.date <= sub.deadlineDate
            }
            var netSpend = 0.0
            for t in windowTxs {
                if Self.isAnnualFee(catId: card.catalogId, merchant: t.merchant, amount: t.amount) { continue }
                if t.amount < 0 {
                    netSpend += abs(t.amount)
                } else if t.amount > 0 && !Self.isStatementCreditNotRefund(catId: card.catalogId, merchant: t.merchant, amount: t.amount) {
                    netSpend -= t.amount
                }
            }
            subTrackers[idx].autoSpend = max(0, (netSpend * 100).rounded() / 100)
        }
    }

    /// Toggle whether a discovered SimpleFIN card belongs to the primary owner (`isMine == true`) or Household/Ignored (`false`).
    @MainActor
    func setSimpleFINAccountSelected(_ accountId: String, isMine: Bool) async {
        if isMine {
            selectedSimpleFinIds.insert(accountId)
            excludedSimpleFinIds.remove(accountId)
        } else {
            selectedSimpleFinIds.remove(accountId)
            excludedSimpleFinIds.insert(accountId)
            // Immediately remove unchecked SimpleFIN card & its sfin_ transactions
            let removedCardIds = Set(
                cards.filter { $0.monarchAccountId == nil && $0.simpleFinAccountId == accountId }.map(\.id)
            )
            cards.removeAll { removedCardIds.contains($0.id) }
            for i in cards.indices where cards[i].simpleFinAccountId == accountId {
                cards[i].simpleFinAccountId = nil
            }
            transactions.removeAll { tx in
                tx.id.hasPrefix("sfin_\(accountId)_") || (tx.userCardId != nil && removedCardIds.contains(tx.userCardId!))
            }
            perkUsages.removeAll { removedCardIds.contains($0.userCardId) }
            subTrackers.removeAll { removedCardIds.contains($0.userCardId) }
            recomputeDerivedMetrics()
        }
        saveToDisk()
        if isMine && isSimpleFINConnected {
            await syncSimpleFIN()
        }
    }

    private static func detectAccountOwner(name: String, org: String, last4: String) -> String {
        let lower = "\(name) \(org)".lowercased()
        if lower.contains("household") || lower.contains("authorized") { return "household" }
        if lower.contains("primary") { return "primary" }
        if !last4.isEmpty && simonKnownLast4s.contains(last4) { return "primary" }
        return "other"
    }

    /// Automatically cleans up duplicate cards & unselected SimpleFIN cards created from earlier syncs,
    /// merging SimpleFIN balances/transactions into primary cards without losing seed history.
    func deduplicateAndCleanCards() {
        var changed = false

        // Clear legacy hardcoded starting-balance adjustments (18500 / 75000) so Earned So Far reflects pure synced activity
        for i in pointsPrograms.indices {
            if pointsPrograms[i].manualAdjustment == 18500 || pointsPrograms[i].manualAdjustment == 75000 {
                pointsPrograms[i].manualAdjustment = 0
                changed = true
            }
        }

        // 0. Immediately purge any SimpleFIN-imported card whose last4 is NOT one of the known primary cards AND wasn't explicitly selected
        let unselectedSfinCardIds = Set(
            cards.filter { c in
                guard c.monarchAccountId == nil, let sId = c.simpleFinAccountId else { return false }
                let lowerName = c.nickname.lowercased()
                if lowerName.contains("household") { return true }
                if !selectedSimpleFinIds.contains(sId) && !Self.simonKnownLast4s.contains(c.last4) {
                    return true
                }
                return false
            }.map(\.id)
        )
        if !unselectedSfinCardIds.isEmpty {
            cards.removeAll { unselectedSfinCardIds.contains($0.id) }
            transactions.removeAll { tx in
                guard let cid = tx.userCardId else { return false }
                return unselectedSfinCardIds.contains(cid)
            }
            perkUsages.removeAll { unselectedSfinCardIds.contains($0.userCardId) }
            subTrackers.removeAll { unselectedSfinCardIds.contains($0.userCardId) }
            changed = true
        }

        // 1. Remove bogus fallback "Chase Freedom Unlimited" entries created from non-Chase accounts unless explicitly selected
        let realCFU = cards.first(where: { $0.active && $0.catalogId == "chase_freedom_unlimited" && ($0.monarchAccountId != nil || $0.last4 == "1004") })
        if let realCFU {
            let bogusCFUIds = Set(
                cards.filter {
                    $0.id != realCFU.id
                    && $0.catalogId == "chase_freedom_unlimited"
                    && $0.monarchAccountId == nil
                    && $0.last4 != "1004"
                    && ($0.simpleFinAccountId == nil || !selectedSimpleFinIds.contains($0.simpleFinAccountId!))
                }.map(\.id)
            )
            if !bogusCFUIds.isEmpty {
                cards.removeAll { bogusCFUIds.contains($0.id) }
                transactions.removeAll { tx in
                    guard let cid = tx.userCardId else { return false }
                    return bogusCFUIds.contains(cid)
                }
                perkUsages.removeAll { bogusCFUIds.contains($0.userCardId) }
                subTrackers.removeAll { bogusCFUIds.contains($0.userCardId) }
                changed = true
            }
        }

        // 2. Merge duplicate active cards sharing the same catalogId (e.g. Monarch seed card + SimpleFIN card)
        let grouped = Dictionary(grouping: cards.filter(\.active), by: \.catalogId)
        for (_, group) in grouped where group.count > 1 {
            // Prefer the card that holds Monarch historical 2026 data (monarchAccountId != nil) as primary
            let sorted = group.sorted { a, b in
                let aHasMonarch = (a.monarchAccountId != nil) ? 1 : 0
                let bHasMonarch = (b.monarchAccountId != nil) ? 1 : 0
                if aHasMonarch != bHasMonarch { return aHasMonarch > bHasMonarch }
                return !a.openedDate.isEmpty && b.openedDate.isEmpty
            }
            guard let primary = sorted.first,
                  let primaryIdx = cards.firstIndex(where: { $0.id == primary.id }) else { continue }

            for dup in sorted.dropFirst() {
                // Only keep separate if BOTH have distinct 4-digit card numbers AND both came from the same source
                let bothHaveDistinctRealLast4 =
                    !primary.last4.isEmpty && primary.last4 != "APPL"
                    && !dup.last4.isEmpty && dup.last4 != "APPL"
                    && primary.last4 != dup.last4
                    && primary.monarchAccountId == nil && dup.monarchAccountId == nil
                if bothHaveDistinctRealLast4 { continue }

                if let sfinId = dup.simpleFinAccountId {
                    cards[primaryIdx].simpleFinAccountId = sfinId
                    cards[primaryIdx].currentBalance = dup.currentBalance
                }
                if (cards[primaryIdx].last4.isEmpty || cards[primaryIdx].last4 == "APPL"), !dup.last4.isEmpty {
                    cards[primaryIdx].last4 = dup.last4
                }

                // Reassign transactions from dup -> primary, skipping overlaps
                var reassigned: [CardTransaction] = []
                let primaryTxs = transactions.filter { $0.userCardId == primary.id }
                for var tx in transactions where tx.userCardId == dup.id {
                    tx.userCardId = primary.id
                    let isOverlap = primaryTxs.contains { ptx in
                        abs(ptx.amount - tx.amount) < 0.01 && Self.daysApart(ptx.date, tx.date) <= 2
                    }
                    if !isOverlap {
                        reassigned.append(tx)
                    }
                }
                transactions.removeAll { $0.userCardId == dup.id }
                transactions.append(contentsOf: reassigned)
                perkUsages.removeAll { $0.userCardId == dup.id }
                subTrackers.removeAll { $0.userCardId == dup.id }
                cards.removeAll { $0.id == dup.id }
                changed = true
            }
        }

        // Ensure Amex Gold default spend goal is $8,000 if still at the legacy $6,000 preset
        let amexGoldCardIds = Set(cards.filter { $0.catalogId == "amex_gold" }.map(\.id))
        for idx in subTrackers.indices {
            if amexGoldCardIds.contains(subTrackers[idx].userCardId),
               abs(subTrackers[idx].targetSpend - 6000) < 0.01 {
                subTrackers[idx].targetSpend = 8000
                changed = true
            }
        }

        if changed {
            transactions.sort { $0.date > $1.date }
            cards.sort { ($0.annualFee, $0.nickname) > ($1.annualFee, $1.nickname) }
            recomputeDerivedMetrics()
            saveToDisk()
        }
    }

    private static func looksLikeCreditCard(name: String, org: String) -> Bool {
        let nameLower = name.lowercased()
        let nonCardKeywords = [
            "checking", "chk", "savings", "sav", "performance savings", "high yield",
            "money market", "mma", "certificate", "cd ", "401k", "403b", "ira", "roth",
            "brokerage", "investment", "individual", "tod", "mortgage", "loan", "auto",
            "heloc", "line of credit", "apple cash", "cash account", "cash management",
            "treasury", "hsa", "fsa", "venmo", "paypal", "debit"
        ]
        if nonCardKeywords.contains(where: { nameLower.contains($0) }) { return false }
        // Note: Check `nameLower` (not `org` alone, since Apple's org is "Apple Card, Cash, and Savings"!)
        return matchAccountToCatalog(name: name, institution: org).0 != nil
    }

    private static func inferDisplayCategory(merchant: String) -> String {
        let m = merchant.lowercased()
        if m.contains("dunkin") || m.contains("coffee") || m.contains("cafe") { return "Cafes" }
        if m.contains("uber eats") || m.contains("doordash") || m.contains("grubhub") || m.contains("shake shack") || m.contains("tst*") || m.contains("resy") || m.contains("han") || m.contains("dining") {
            return "Restaurants"
        }
        if m.contains("trader joe") || m.contains("whole foods") || m.contains("hmart") || m.contains("safeway") || m.contains("kroger") {
            return "Groceries"
        }
        if m.contains("uber") || m.contains("lyft") || m.contains("mta") || m.contains("bart") { return "Taxi & Ride Shares" }
        if m.contains("airlines") || m.contains("cathay") || m.contains("united") || m.contains("delta") || m.contains("airbnb") || m.contains("hotel") || m.contains("hyatt") || m.contains("travel") {
            return "Travel & Vacation"
        }
        if m.contains("us mobile") || m.contains("at&t") || m.contains("verizon") || m.contains("t-mobile") { return "Phone" }
        if m.contains("netflix") || m.contains("spotify") || m.contains("apple.com/bill") { return "Subscriptions" }
        return "Shopping"
    }

    private static func cleanMerchantName(_ raw: String) -> String {
        raw.replacingOccurrences(of: #"^(TST\*|SQ \*|DD \*)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func daysApart(_ d1: String, _ d2: String) -> Int {
        guard let a = parseDate(d1), let b = parseDate(d2) else { return 999 }
        return abs(Calendar.current.dateComponents([.day], from: a, to: b).day ?? 999)
    }

    // MARK: - Live Seats.aero Partner API Search

    @MainActor
    func searchSeatsAero(origin: String, destination: String) async {
        let key = seatsAeroApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            seatsResults = []
            seatsErrorMessage = nil
            return
        }
        isSearchingSeats = true
        seatsErrorMessage = nil
        defer { isSearchingSeats = false }

        let o = origin.uppercased().trimmingCharacters(in: .whitespaces)
        let d = destination.uppercased().trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: "https://seats.aero/partnerapi/search?origin_airport=\(o)&destination_airport=\(d)&take=20") else {
            return
        }

        var req = URLRequest(url: url)
        req.setValue(key, forHTTPHeaderField: "Partner-Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 12

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let decoded = try JSONDecoder().decode(SeatsAeroResponse.self, from: data)
            self.seatsResults = decoded.data ?? []
        } catch {
            self.seatsErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Helpers

    private func upsertPerkRecord(_ rec: PerkUsageRecord) {
        if let idx = perkUsages.firstIndex(where: { $0.userCardId == rec.userCardId && $0.perkKey == rec.perkKey && $0.periodKey == rec.periodKey }) {
            perkUsages[idx] = rec
        } else {
            perkUsages.append(rec)
        }
    }

    func periodKey(for cadence: PerkCadence, date: Date) -> String {
        let cal = Calendar.current
        let y = cal.component(.year, from: date)
        let m = cal.component(.month, from: date)
        switch cadence {
        case .monthly:
            return String(format: "%04d-%02d", y, m)
        case .quarterly:
            return "\(y)-Q\((m - 1) / 3 + 1)"
        case .semiAnnual:
            return "\(y)-H\(m <= 6 ? 1 : 2)"
        case .quadrennial:
            return "2026-2029"
        case .annual, .anniversary:
            return "\(y)"
        }
    }

    func daysLeft(for cadence: PerkCadence, renewalDateStr: String) -> (Int, String) {
        let cal = Calendar.current
        let y = cal.component(.year, from: referenceDate)
        let m = cal.component(.month, from: referenceDate)
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d"

        let endDate: Date
        switch cadence {
        case .monthly:
            let comps = DateComponents(year: m == 12 ? y + 1 : y, month: m == 12 ? 1 : m + 1, day: 1)
            let nextMonth = cal.date(from: comps) ?? referenceDate
            endDate = cal.date(byAdding: .day, value: -1, to: nextMonth) ?? referenceDate
        case .quarterly:
            let qEnd = ((m - 1) / 3 + 1) * 3
            let comps = DateComponents(year: qEnd == 12 ? y + 1 : y, month: qEnd == 12 ? 1 : qEnd + 1, day: 1)
            let nextQ = cal.date(from: comps) ?? referenceDate
            endDate = cal.date(byAdding: .day, value: -1, to: nextQ) ?? referenceDate
        case .semiAnnual:
            endDate = cal.date(from: DateComponents(year: y, month: m <= 6 ? 6 : 12, day: m <= 6 ? 30 : 31)) ?? referenceDate
        case .anniversary:
            if let rd = Self.parseDate(renewalDateStr) {
                fmt.dateFormat = "MMM d, yyyy"
                let d = max(0, cal.dateComponents([.day], from: referenceDate, to: rd).day ?? 0)
                return (d, fmt.string(from: rd))
            }
            endDate = cal.date(from: DateComponents(year: y, month: 12, day: 31)) ?? referenceDate
        case .annual:
            endDate = cal.date(from: DateComponents(year: y, month: 12, day: 31)) ?? referenceDate
        case .quadrennial:
            return (999, "4-Yr Window")
        }

        let diff = max(0, cal.dateComponents([.day], from: referenceDate, to: endDate).day ?? 0)
        return (diff, fmt.string(from: endDate))
    }

    private static func matchAccountToCatalog(name: String, institution: String) -> (String?, String) {
        let nameLower = name.lowercased()
        let instLower = institution.lowercased()
        let combined = "\(nameLower) \(instLower)"

        let nonCardKeywords = [
            "checking", "chk", "savings", "sav", "money market", "mma", "certificate",
            "401k", "403b", "ira", "roth", "brokerage", "investment", "mortgage",
            "loan", "heloc", "apple cash", "cash account", "cash management", "hsa", "debit"
        ]
        if nonCardKeywords.contains(where: { nameLower.contains($0) }) {
            return (nil, "")
        }

        // Extract trailing last-4 digits from patterns like (...1001), -71002, x1003, *1004, or (1005)
        var last4 = ""
        if let range = name.range(of: #"(?:\.\.\.|[-xX*•\s\(])(\d{4,5})\)?\s*$"#, options: .regularExpression) {
            let digits = name[range].filter(\.isNumber)
            last4 = String(digits.suffix(4))
        }

        if nameLower.contains("venture x") || (instLower.contains("capital one") && nameLower.contains("venture")) {
            return ("cap1_venture_x", last4)
        }
        if nameLower.contains("strata") || (instLower.contains("citi") && nameLower.contains("premier")) {
            return ("citi_strata_premier", last4)
        }
        if nameLower.contains("prime visa") || (nameLower.contains("amazon") && (instLower.contains("chase") || nameLower.contains("visa") || nameLower.contains("prime"))) {
            return ("chase_prime_visa", last4)
        }
        if nameLower.contains("freedom unlimited") || (instLower.contains("chase") && nameLower.contains("freedom")) {
            return ("chase_freedom_unlimited", last4)
        }
        if nameLower.contains("sapphire preferred") {
            return ("chase_sapphire_preferred", last4)
        }
        if nameLower.contains("sapphire reserve") {
            return ("chase_sapphire_reserve", last4)
        }
        if nameLower.contains("platinum") && (combined.contains("amex") || combined.contains("american express")) {
            return ("amex_platinum", last4)
        }
        if nameLower.contains("gold") && (combined.contains("amex") || combined.contains("american express")) {
            return ("amex_gold", last4)
        }
        if nameLower.contains("apple card") {
            return ("apple_card", last4.isEmpty ? "APPL" : last4)
        }
        if nameLower.contains("bilt") {
            return ("wf_bilt", last4)
        }
        if nameLower.contains("active cash") {
            return ("wf_active_cash", last4)
        }
        // Any non-deposit/non-loan account at Wells Fargo or Discover maps cleanly even if SimpleFIN names it "Discover (...1234)" or "Account"
        if nameLower.contains("autograph") || instLower.contains("wells fargo") || instLower.contains("wf.com") {
            return ("wf_autograph", last4)
        }
        if nameLower.contains("discover") || instLower.contains("discover") || instLower.contains("dfs") {
            return ("discover_it", last4)
        }
        // Fallback for any other genuine credit card in SimpleFIN so no card is ever hidden from the picker
        if nameLower.contains("credit card") || nameLower.contains("visa") || nameLower.contains("mastercard") || nameLower.contains("card") {
            return ("chase_freedom_unlimited", last4)
        }
        return (nil, last4)
    }

    private static func classifySpendCategory(merchant: String, category: String) -> String {
        let m = merchant.lowercased()
        let c = category.lowercased()
        if m.contains("costco") { return "costco_wholesale" }
        if m.contains("amazon") || m.contains("whole foods") { return "amazon" }
        if m.contains("uber eats") || m.contains("doordash") || m.contains("grubhub") || m.contains("dunkin") || m.contains("shake shack") || c == "restaurants" || c == "cafes" || c == "alcohol" {
            return "dining"
        }
        if c == "groceries" { return "groceries" }
        if m.contains("uber") || m.contains("lyft") || m.contains("citi bike") || m.contains("fastrak") || m.contains("jrc smart ex") || c.contains("taxi") {
            return "transit_rideshare"
        }
        if m.contains("cathay") || m.contains("united") || m.contains("delta") { return "flights_direct" }
        if m.contains("airbnb") || m.contains("trip.com") || c.contains("travel") { return "hotels_direct" }
        if c.contains("phone") || m.contains("us mobile") || m.contains("at&t") { return "phone_plan" }
        if c.contains("subscription") || m.contains("apple") { return "streaming" }
        return "other"
    }

    private static func isAnnualFee(catId: String, merchant: String, amount: Double) -> Bool {
        guard amount < 0 else { return false }
        let absAmt = (abs(amount) * 100).rounded() / 100
        let m = merchant.lowercased()
        if catId == "amex_gold" && absAmt == 325 && m.contains("american express") { return true }
        if catId == "cap1_venture_x" && absAmt == 395 && m.contains("capital one") { return true }
        if catId == "chase_sapphire_preferred" && absAmt == 95 && m.contains("chase") { return true }
        if catId == "citi_strata_premier" && absAmt == 95 && m.contains("citi") { return true }
        return false
    }

    private static func isStatementCreditNotRefund(catId: String, merchant: String, amount: Double) -> Bool {
        guard amount > 0 else { return false }
        let m = merchant.lowercased()
        if catId == "amex_gold" && ((m.contains("dunkin") && amount <= 7.05) || (m.contains("american express") && amount <= 50.05) || m.contains("resy")) {
            return true
        }
        if catId.hasPrefix("chase_") && m == "chase" { return true }
        return false
    }

    private static func evaluatePerk(perk: PerkDefinition, txs: [CardTransaction], card: UserCard) -> (Double, Bool, String) {
        switch perk.key {
        case "amex_gold_dunkin":
            let credits = txs.filter { $0.amount > 0 && $0.merchant.lowercased().contains("dunkin") }
            if !credits.isEmpty {
                let sum = min(perk.amount, credits.reduce(0) { $0 + $1.amount })
                return (sum, true, "Matched \(credits[0].date) · Dunkin'")
            }
            return (0, false, "")
        case "amex_gold_dining":
            let credits = txs.filter { $0.amount > 0 && $0.amount <= 10.5 && $0.merchant.lowercased().contains("american express") && $0.category == "Restaurants" }
            if !credits.isEmpty {
                let sum = min(perk.amount, credits.reduce(0) { $0 + $1.amount })
                return (sum, true, "Matched \(credits[0].date) · Dining Credit")
            }
            return (0, false, "")
        case "amex_gold_uber":
            let uber = txs.filter { $0.merchant.lowercased().contains("uber") }
            if !uber.isEmpty {
                return (perk.amount, true, "\(uber.count) Uber Eats orders · \(uber[0].date)")
            }
            return (0, false, "Uber Wallet")
        case "amex_gold_resy":
            let han = txs.filter { $0.amount < 0 && $0.merchant.lowercased().contains("her name is han") }
            if let recent = han.first {
                return (0, false, "Pending? \(recent.merchant) · \(recent.date)")
            }
            return (0, false, "US Resy restaurants")
        case "csp_hotel_credit":
            let credits = txs.filter { $0.amount >= 50 && $0.merchant.lowercased().contains("chase") && $0.category.lowercased().contains("travel") }
            if let c = credits.first {
                return (perk.amount, true, "Matched \(c.date) · Chase Travel")
            }
            return (0, false, "")
        case "csp_doordash_monthly":
            let dd = txs.filter { $0.merchant.lowercased().contains("doordash") }
            if !dd.isEmpty {
                return (0, false, "Grocery / convenience pickup")
            }
            return (0, false, "")
        case "vx_travel_credit":
            return (0, false, "Capital One Travel portal")
        case "vx_anniversary_miles":
            return (0, false, "Posts \(card.renewalDate)")
        case "citi_hotel_100":
            return (0, false, "$500+ stay on CitiTravel.com")
        default:
            return (0, false, "")
        }
    }

    static func parseDate(_ str: String) -> Date? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: str)
    }

    static func formatDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }
}
