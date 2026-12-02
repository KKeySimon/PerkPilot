import Foundation
import SwiftUI

enum CardTheme: String, Codable, CaseIterable {
    case amexGold = "amex-gold"
    case ventureX = "venture-x"
    case sapphire = "sapphire"
    case sapphireDark = "sapphire-dark"
    case citiStrata = "citi-strata"
    case freedom = "freedom"
    case primeVisa = "prime-visa"
    case appleCard = "apple-card"
    case discover = "discover"
    case bilt = "bilt"
    case wfRed = "wf-red"
    case platinum = "platinum"

    var gradient: LinearGradient {
        switch self {
        case .amexGold:
            return LinearGradient(colors: [Color(red: 0.87, green: 0.62, blue: 0.16), Color(red: 0.56, green: 0.31, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .ventureX:
            return LinearGradient(colors: [Color(red: 0.12, green: 0.23, blue: 0.54), Color(red: 0.05, green: 0.09, blue: 0.20)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .sapphire:
            return LinearGradient(colors: [Color(red: 0.15, green: 0.39, blue: 0.92), Color(red: 0.10, green: 0.22, blue: 0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .sapphireDark:
            return LinearGradient(colors: [Color(red: 0.12, green: 0.11, blue: 0.35), Color(red: 0.19, green: 0.18, blue: 0.51)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .citiStrata:
            return LinearGradient(colors: [Color(red: 0.03, green: 0.38, blue: 0.28), Color(red: 0.02, green: 0.22, blue: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .freedom:
            return LinearGradient(colors: [Color(red: 0.22, green: 0.27, blue: 0.35), Color(red: 0.11, green: 0.15, blue: 0.22)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .primeVisa:
            return LinearGradient(colors: [Color(red: 0.13, green: 0.17, blue: 0.24), Color(red: 0.03, green: 0.05, blue: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .appleCard:
            return LinearGradient(colors: [Color(red: 0.92, green: 0.94, blue: 0.97), Color(red: 0.78, green: 0.82, blue: 0.88)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .discover:
            return LinearGradient(colors: [Color(red: 0.92, green: 0.35, blue: 0.05), Color(red: 0.60, green: 0.20, blue: 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .bilt:
            return LinearGradient(colors: [Color(red: 0.14, green: 0.14, blue: 0.17), Color(red: 0.05, green: 0.05, blue: 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .wfRed:
            return LinearGradient(colors: [Color(red: 0.73, green: 0.11, blue: 0.11), Color(red: 0.45, green: 0.08, blue: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .platinum:
            return LinearGradient(colors: [Color(red: 0.70, green: 0.75, blue: 0.82), Color(red: 0.36, green: 0.41, blue: 0.49)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    var foreground: Color {
        switch self {
        case .appleCard, .platinum:
            return Color(red: 0.07, green: 0.09, blue: 0.15)
        case .amexGold:
            return Color(red: 1.0, green: 0.97, blue: 0.88)
        case .primeVisa:
            return Color(red: 0.35, green: 0.78, blue: 0.98)
        default:
            return .white
        }
    }
}

struct SpendCategory: Identifiable, Hashable {
    let key: String
    let label: String
    let sfSymbol: String
    let detail: String
    var id: String { key }
}

struct MerchantHint: Identifiable {
    let id = UUID()
    let keywords: [String]
    let categoryKey: String
    let tip: String
}

enum PerkCadence: String, Codable, CaseIterable {
    case monthly = "monthly"
    case quarterly = "quarterly"
    case semiAnnual = "semi_annual"
    case annual = "annual"
    case anniversary = "anniversary"
    case quadrennial = "quadrennial"

    var badgeLabel: String {
        switch self {
        case .monthly: return "Monthly"
        case .quarterly: return "Quarterly"
        case .semiAnnual: return "Semi-Annual"
        case .annual: return "Calendar Yr"
        case .anniversary: return "Anniversary Yr"
        case .quadrennial: return "Every 4 Yrs"
        }
    }
}

struct PerkDefinition: Identifiable, Codable, Hashable {
    let key: String
    let title: String
    let cadence: PerkCadence
    let amount: Double
    let annualMax: Double
    let enrollmentRequired: Bool
    let summary: String
    var id: String { key }
}

struct SoftPerk: Identifiable, Codable, Hashable {
    var id: String { title }
    let title: String
    let estValue: Double
    let note: String
}

struct SUBPreset: Codable, Hashable {
    let bonusAmount: Int
    let bonusUnit: String
    let targetSpend: Double
    let months: Int
}

struct CardCatalogEntry: Identifiable, Hashable {
    let catalogId: String
    let name: String
    let issuer: String
    let network: String
    let annualFee: Double
    let pointsProgram: String
    let theme: CardTheme
    let defaultSUB: SUBPreset?
    let multipliers: [String: Double]
    let highlights: String
    let perks: [PerkDefinition]
    let softPerks: [SoftPerk]
    var id: String { catalogId }
}

// MARK: - Persisted User State Models

struct UserCard: Identifiable, Codable, Hashable {
    var id: UUID
    var catalogId: String
    var nickname: String
    var last4: String
    var issuer: String
    var network: String
    var annualFee: Double
    var openedDate: String
    var renewalDate: String
    var monarchAccountId: String?
    var simpleFinAccountId: String? = nil
    var currentBalance: Double
    var pointsProgram: String
    var theme: CardTheme
    var active: Bool
}

struct PerkUsageRecord: Identifiable, Codable, Hashable {
    var id: String { "\(userCardId.uuidString)|\(perkKey)|\(periodKey)" }
    var userCardId: UUID
    var perkKey: String
    var periodKey: String
    var usedAmount: Double
    var maxAmount: Double
    var autoDetected: Bool
    var manualOverride: Bool
    var matchedSummary: String
}

struct PointsProgramState: Identifiable, Codable, Hashable {
    var id: String { programKey }
    var programKey: String
    var name: String
    var shortName: String
    var isTransferable: Bool
    var autoEarned2026: Int
    var manualAdjustment: Int
    var cppValuation: Double
    var hexColor: String

    var totalBalance: Int {
        max(0, autoEarned2026 + manualAdjustment)
    }

    var estimatedUSD: Double {
        Double(totalBalance) * (cppValuation / 100.0)
    }
}

struct SUBTracker: Identifiable, Codable, Hashable {
    var id: UUID { userCardId }
    var userCardId: UUID
    var bonusAmount: Int
    var bonusUnit: String
    var targetSpend: Double
    var autoSpend: Double
    var manualSpendAdj: Double
    var startDate: String
    var deadlineDate: String

    var currentSpend: Double {
        max(0, autoSpend + manualSpendAdj)
    }

    var remainingSpend: Double {
        max(0, targetSpend - currentSpend)
    }

    var progress: Double {
        guard targetSpend > 0 else { return 1.0 }
        return min(1.0, currentSpend / targetSpend)
    }

    var isCompleted: Bool {
        currentSpend >= targetSpend - 0.01
    }
}

struct CardTransaction: Identifiable, Codable, Hashable {
    let id: String
    let date: String
    let accountId: String
    var userCardId: UUID?
    let merchant: String
    let category: String
    let amount: Double
    var multiplierUsed: Double
    var estimatedPoints: Double
}

struct PartnerRatioEntry: Codable, Hashable, Identifiable {
    var id: String { "\(program)-\(ratioText)" }
    let program: String
    let label: String
    let ratioText: String
    let multiplier: Double

    enum CodingKeys: String, CodingKey {
        case program, label, multiplier
        case ratioText = "ratio_text"
    }
}

struct TransferPartnerItem: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let code: String
    let category: String // "airline" or "hotel"
    let alliance: String
    let transferTime: String
    let ratios: [PartnerRatioEntry]
    var activeBonus: String?
    var pointValueUSD: Double
    let sweetSpot: String

    enum CodingKeys: String, CodingKey {
        case id, name, code, category, alliance, ratios
        case transferTime = "transfer_time"
        case activeBonus = "active_bonus"
        case pointValueUSD = "point_value_usd"
        case sweetSpot = "sweet_spot"
    }

    init(
        id: String,
        name: String,
        code: String,
        category: String,
        alliance: String,
        transferTime: String,
        ratios: [PartnerRatioEntry],
        activeBonus: String?,
        pointValueUSD: Double,
        sweetSpot: String
    ) {
        self.id = id
        self.name = name
        self.code = code
        self.category = category
        self.alliance = alliance
        self.transferTime = transferTime
        self.ratios = ratios
        self.activeBonus = activeBonus
        self.pointValueUSD = pointValueUSD
        self.sweetSpot = sweetSpot
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        code = try c.decode(String.self, forKey: .code)
        category = try c.decode(String.self, forKey: .category)
        alliance = try c.decode(String.self, forKey: .alliance)
        transferTime = try c.decode(String.self, forKey: .transferTime)
        ratios = try c.decode([PartnerRatioEntry].self, forKey: .ratios)
        activeBonus = try c.decodeIfPresent(String.self, forKey: .activeBonus)
        let fallbackVal = (category == "hotel") ? 0.008 : 0.014
        pointValueUSD = try c.decodeIfPresent(Double.self, forKey: .pointValueUSD) ?? fallbackVal
        sweetSpot = try c.decode(String.self, forKey: .sweetSpot)
    }
}

struct TransferPartnersFeed: Codable {
    var version: String
    var updatedAt: String
    var source: String
    var partners: [TransferPartnerItem]

    enum CodingKeys: String, CodingKey {
        case version, source, partners
        case updatedAt = "updated_at"
    }
}

struct TransferPartner: Identifiable, Hashable {
    let id: String
    let name: String
    let code: String
    let alliance: String
    let ratios: [String: Double]
    let sweetSpot: String
}

struct HydratedPerk: Identifiable, Hashable {
    var id: String { "\(card.id.uuidString)-\(definition.key)-\(periodKey)" }
    let card: UserCard
    let definition: PerkDefinition
    let periodKey: String
    let usedAmount: Double
    let remainingAmount: Double
    let autoDetected: Bool
    let matchedSummary: String
    let daysLeft: Int
    let expiresLabel: String
    let isFutureAnniversary: Bool

    var isUsed: Bool {
        usedAmount >= definition.amount - 0.01
    }

    var progress: Double {
        guard definition.amount > 0 else { return 0 }
        return min(1.0, usedAmount / definition.amount)
    }
}

// MARK: - Monarch Snapshot Decoding

struct MonarchSnapshot: Codable {
    let synced_at: String?
    let accounts: [MonarchAccountRaw]
    let finicity_excluded: FinicityExcluded?
    let transactions: [MonarchTxRaw]
}

struct MonarchAccountRaw: Codable {
    let id: String
    let name: String
    let balance: Double?
    let institution: String?
}

struct FinicityExcluded: Codable {
    let hidden_account_count: Int
    let institutions: [String]
    let conversion_url: String
}

struct MonarchTxRaw: Codable {
    let id: String
    let date: String
    let merchant: String?
    let amount: Double
    let category: String?
    let account: String?
    let account_id: String?
}

// MARK: - Seats.aero API Decoding

struct SeatsAeroResponse: Codable {
    let data: [SeatsAeroRow]?
}

struct SeatsAeroRow: Identifiable, Codable {
    var id: String { rowID ?? UUID().uuidString }
    let rowID: String?
    let Date: String?
    let Source: String?
    let YAvailable: Bool?
    let JAvailable: Bool?
    let FAvailable: Bool?
    let YMileageCost: String?
    let JMileageCost: String?
    let FMileageCost: String?

    enum CodingKeys: String, CodingKey {
        case rowID = "ID"
        case Date, Source, YAvailable, JAvailable, FAvailable, YMileageCost, JMileageCost, FMileageCost
    }
}

struct DiscoveredSimpleFINAccount: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let orgName: String
    let last4: String
    let balance: Double
    let catalogId: String
    let ownerHint: String // "primary", "household", or "other"
}

struct PersistedAppState: Codable {
    var cards: [UserCard]
    var perkUsages: [PerkUsageRecord]
    var pointsPrograms: [PointsProgramState]
    var subTrackers: [SUBTracker]
    var transactions: [CardTransaction]
    var finicityExcluded: FinicityExcluded?
    var seatsAeroApiKey: String
    var lastSyncedAt: String
    var discoveredSimpleFINAccounts: [DiscoveredSimpleFINAccount]? = nil
    var selectedSimpleFinIds: [String]? = nil
    var excludedSimpleFinIds: [String]? = nil
    var customPartnerValuesUSD: [String: Double]? = nil
}
