import Foundation

enum CatalogData {
    static let spendCategories: [SpendCategory] = [
        SpendCategory(key: "dining", label: "Restaurants & Cafes", sfSymbol: "fork.knife", detail: "Dine-in, takeout, coffee shops, bars & delivery"),
        SpendCategory(key: "groceries", label: "Supermarkets", sfSymbol: "cart.fill", detail: "US supermarkets & grocery stores (excl. Costco/Target)"),
        SpendCategory(key: "online_grocery", label: "Online Grocery", sfSymbol: "bag.fill", detail: "Instacart, Whole Foods online, Kroger Pay"),
        SpendCategory(key: "amazon", label: "Amazon & Whole Foods", sfSymbol: "shippingbox.fill", detail: "Amazon.com, Whole Foods Market & Amazon Fresh"),
        SpendCategory(key: "flights_direct", label: "Flights (Direct)", sfSymbol: "airplane", detail: "Booked directly with airlines"),
        SpendCategory(key: "hotels_direct", label: "Hotels & Airbnb", sfSymbol: "bed.double.fill", detail: "Direct hotel stays & Airbnb"),
        SpendCategory(key: "portal_travel", label: "Travel Portals", sfSymbol: "safari.fill", detail: "Capital One Travel, CitiTravel.com & Chase Travel"),
        SpendCategory(key: "transit_rideshare", label: "Uber, Lyft & Transit", sfSymbol: "tram.fill", detail: "Rideshares, subways, tolls & Shinkansen"),
        SpendCategory(key: "gas_ev", label: "Gas & EV Charging", sfSymbol: "bolt.car.fill", detail: "Gas stations, Superchargers & EV networks"),
        SpendCategory(key: "phone_plan", label: "Cell Phone Plans", sfSymbol: "iphone", detail: "Wireless bills + automatic Cell Phone Protection"),
        SpendCategory(key: "costco_wholesale", label: "Costco (Visa Only)", sfSymbol: "building.2.fill", detail: "US Costco warehouses only accept Visa credit cards"),
        SpendCategory(key: "drugstores", label: "Drugstores", sfSymbol: "cross.case.fill", detail: "CVS, Walgreens & Duane Reade"),
        SpendCategory(key: "streaming", label: "Streaming & Digital", sfSymbol: "play.tv.fill", detail: "Apple, Spotify, Netflix, YouTube"),
        SpendCategory(key: "apple_pay", label: "Apple Pay Tap", sfSymbol: "wave.3.right.circle.fill", detail: "Non-bonused contactless Apple Pay retail"),
        SpendCategory(key: "other", label: "Everything Else", sfSymbol: "sparkles", detail: "Insurance, utilities, medical, taxes & catch-all")
    ]

    static let merchantHints: [MerchantHint] = [
        MerchantHint(keywords: ["costco"], categoryKey: "costco_wholesale", tip: "Costco US warehouses accept Visa credit cards only—Venture X earns 2x everywhere while Amex & Mastercard won't swipe."),
        MerchantHint(keywords: ["whole foods", "amazon", "audible", "aws"], categoryKey: "amazon", tip: "Prime Visa earns an uncapped 5% back at Amazon.com & Whole Foods."),
        MerchantHint(keywords: ["dunkin"], categoryKey: "dining", tip: "Use Amex Gold first each month to trigger your $7 Dunkin' credit + 4x MR!"),
        MerchantHint(keywords: ["grubhub", "five guys", "cheesecake", "goldbelly", "wine.com"], categoryKey: "dining", tip: "Use Amex Gold first each month to trigger your $10 Dining Credit + 4x MR!"),
        MerchantHint(keywords: ["resy", "her name is han"], categoryKey: "dining", tip: "Pay directly with Amex Gold at US Resy restaurants to trigger your $50 semi-annual Resy credit + 4x MR!"),
        MerchantHint(keywords: ["doordash"], categoryKey: "dining", tip: "Keep Sapphire Preferred linked for DashPass + $10/mo convenience/grocery pickup credit; Amex Gold earns 4x on pure restaurant spend."),
        MerchantHint(keywords: ["uber", "uber eats"], categoryKey: "transit_rideshare", tip: "Keep Amex Gold in Uber Wallet for $10/mo Uber Cash! Uber Eats codes as 4x Dining on Amex Gold; Apple Pay rides earn 3% on Apple Card."),
        MerchantHint(keywords: ["lyft", "citi bike"], categoryKey: "transit_rideshare", tip: "Chase Sapphire Preferred earns an elevated 5x Chase UR on Lyft rides!"),
        MerchantHint(keywords: ["us mobile", "at&t", "verizon", "t-mobile"], categoryKey: "phone_plan", tip: "Pay wireless bills with Capital One Venture X for 2x miles + up to $800 Visa Infinite Cell Phone Protection!"),
        MerchantHint(keywords: ["trader joe", "hmart", "h mart", "safeway", "wegmans", "kroger"], categoryKey: "groceries", tip: "Amex Gold earns 4x MR at US supermarkets (up to $25k/yr)."),
        MerchantHint(keywords: ["shell", "chevron", "exxon", "supercharger", "evgo"], categoryKey: "gas_ev", tip: "Citi Strata Premier earns 3x ThankYou Points on Gas & EV Charging."),
        MerchantHint(keywords: ["cvs", "walgreens", "duane reade"], categoryKey: "drugstores", tip: "Chase Freedom Unlimited earns 3x Chase UR at drugstores (pools into Sapphire Preferred)!")
    ]

    static let defaultPrograms: [PointsProgramState] = [
        PointsProgramState(programKey: "amex_mr", name: "Amex Membership Rewards", shortName: "Amex MR", isTransferable: true, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.85, hexColor: "#F59E0B"),
        PointsProgramState(programKey: "chase_ur", name: "Chase Ultimate Rewards", shortName: "Chase UR", isTransferable: true, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 2.00, hexColor: "#3B82F6"),
        PointsProgramState(programKey: "cap1_miles", name: "Capital One Miles", shortName: "CapOne Miles", isTransferable: true, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.75, hexColor: "#06B6D4"),
        PointsProgramState(programKey: "citi_typ", name: "Citi ThankYou Points", shortName: "Citi TYP", isTransferable: true, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.75, hexColor: "#10B981"),
        PointsProgramState(programKey: "bilt_pts", name: "Bilt Rewards Points", shortName: "Bilt", isTransferable: true, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 2.05, hexColor: "#A855F7"),
        PointsProgramState(programKey: "wf_rewards", name: "Wells Fargo Rewards", shortName: "WF Rewards", isTransferable: true, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.50, hexColor: "#EF4444"),
        PointsProgramState(programKey: "amazon_pts", name: "Prime Visa Rewards", shortName: "Amazon %", isTransferable: false, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.00, hexColor: "#38BDF8"),
        PointsProgramState(programKey: "apple_cash", name: "Apple Daily Cash", shortName: "Daily Cash", isTransferable: false, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.00, hexColor: "#E2E8F0"),
        PointsProgramState(programKey: "discover_cb", name: "Discover Cashback", shortName: "Discover %", isTransferable: false, autoEarned2026: 0, manualAdjustment: 0, cppValuation: 1.00, hexColor: "#FB923C")
    ]

    static let cards: [String: CardCatalogEntry] = {
        let list: [CardCatalogEntry] = [
            CardCatalogEntry(
                catalogId: "amex_gold",
                name: "American Express® Gold Card",
                issuer: "American Express",
                network: "Amex",
                annualFee: 325,
                pointsProgram: "amex_mr",
                theme: .amexGold,
                defaultSUB: SUBPreset(bonusAmount: 90000, bonusUnit: "Amex MR", targetSpend: 8000, months: 6),
                multipliers: [
                    "dining": 4, "groceries": 4, "online_grocery": 4, "flights_direct": 3,
                    "hotels_direct": 1, "portal_travel": 2, "transit_rideshare": 1, "amazon": 1,
                    "gas_ev": 1, "phone_plan": 1, "streaming": 1, "drugstores": 1,
                    "costco_wholesale": 0, "apple_pay": 1, "other": 1
                ],
                highlights: "Up to $424/yr in Uber, Dining, Dunkin' & Resy credits + 4x Restaurants & US Supermarkets.",
                perks: [
                    PerkDefinition(key: "amex_gold_uber", title: "Uber Cash ($10/mo)", cadence: .monthly, amount: 10, annualMax: 120, enrollmentRequired: false, summary: "Auto-loads $10 Uber Cash on the 1st for US Uber rides or Uber Eats."),
                    PerkDefinition(key: "amex_gold_dining", title: "Dining Credit ($10/mo)", cadence: .monthly, amount: 10, annualMax: 120, enrollmentRequired: true, summary: "Up to $10/mo statement credit at Grubhub, Five Guys, Cheesecake Factory, Goldbelly & Wine.com."),
                    PerkDefinition(key: "amex_gold_dunkin", title: "Dunkin' Credit ($7/mo)", cadence: .monthly, amount: 7, annualMax: 84, enrollmentRequired: true, summary: "Up to $7/mo statement credit at US Dunkin' locations (or reload $7 in Dunkin' app)."),
                    PerkDefinition(key: "amex_gold_resy", title: "Resy Credit ($50 Semi-Annual)", cadence: .semiAnnual, amount: 50, annualMax: 100, enrollmentRequired: true, summary: "$50 Jan–Jun & $50 Jul–Dec when paying directly at US Resy restaurants.")
                ],
                softPerks: [
                    SoftPerk(title: "Purchase & Baggage Protection", estValue: 25, note: "90-day purchase protection up to $10k")
                ]
            ),
            CardCatalogEntry(
                catalogId: "cap1_venture_x",
                name: "Capital One Venture X",
                issuer: "Capital One",
                network: "Visa",
                annualFee: 395,
                pointsProgram: "cap1_miles",
                theme: .ventureX,
                defaultSUB: SUBPreset(bonusAmount: 75000, bonusUnit: "CapOne Miles", targetSpend: 4000, months: 3),
                multipliers: [
                    "dining": 2, "groceries": 2, "online_grocery": 2, "flights_direct": 2,
                    "hotels_direct": 2, "portal_travel": 10, "transit_rideshare": 2, "amazon": 2,
                    "gas_ev": 2, "phone_plan": 2, "streaming": 2, "drugstores": 2,
                    "costco_wholesale": 2, "apple_pay": 2, "other": 2
                ],
                highlights: "$300 Travel Credit + 10k Anniversary Miles + Lounges + 2x everywhere (incl. Costco) + $800 Cell Protection.",
                perks: [
                    PerkDefinition(key: "vx_travel_credit", title: "Capital One Travel Credit ($300/yr)", cadence: .anniversary, amount: 300, annualMax: 300, enrollmentRequired: false, summary: "$300 portal discount each cardmember year on Capital One Travel bookings."),
                    PerkDefinition(key: "vx_anniversary_miles", title: "10,000 Anniversary Miles", cadence: .annual, amount: 175, annualMax: 175, enrollmentRequired: false, summary: "10,000 bonus miles deposited every renewal starting Year 2 (~$175 transfer value)."),
                    PerkDefinition(key: "vx_global_entry", title: "Global Entry / TSA PreCheck ($120)", cadence: .quadrennial, amount: 120, annualMax: 30, enrollmentRequired: false, summary: "Up to $120 statement credit every 4 years for Global Entry or TSA PreCheck.")
                ],
                softPerks: [
                    SoftPerk(title: "Capital One & Priority Pass Lounges", estValue: 120, note: "Unlimited cardholder lounge visits"),
                    SoftPerk(title: "$800 Cell Phone Protection", estValue: 50, note: "Covers wireless line billed to Venture X (e.g. US Mobile)"),
                    SoftPerk(title: "Primary Auto CDW & Hertz President's Circle", estValue: 40, note: "Worldwide primary rental collision coverage")
                ]
            ),
            CardCatalogEntry(
                catalogId: "chase_sapphire_preferred",
                name: "Chase Sapphire Preferred®",
                issuer: "Chase",
                network: "Visa",
                annualFee: 95,
                pointsProgram: "chase_ur",
                theme: .sapphire,
                defaultSUB: SUBPreset(bonusAmount: 60000, bonusUnit: "Chase UR", targetSpend: 4000, months: 3),
                multipliers: [
                    "dining": 3, "groceries": 1, "online_grocery": 3, "flights_direct": 2,
                    "hotels_direct": 2, "portal_travel": 5, "transit_rideshare": 5, "amazon": 1,
                    "gas_ev": 1, "phone_plan": 1, "streaming": 3, "drugstores": 1,
                    "costco_wholesale": 1, "apple_pay": 1, "other": 1
                ],
                highlights: "Unlocks 1:1 Hyatt/Aeroplan/United transfers + $50 Hotel Credit + DashPass & $10/mo DoorDash promo.",
                perks: [
                    PerkDefinition(key: "csp_hotel_credit", title: "Chase Travel Hotel Credit ($50/yr)", cadence: .annual, amount: 50, annualMax: 50, enrollmentRequired: false, summary: "Up to $50 statement credit each anniversary year on Chase Travel hotel stays."),
                    PerkDefinition(key: "csp_doordash_monthly", title: "DoorDash Non-Restaurant Promo ($10/mo)", cadence: .monthly, amount: 10, annualMax: 120, enrollmentRequired: true, summary: "Up to $10 off 1 convenience, grocery, or DashMart pickup order each calendar month.")
                ],
                softPerks: [
                    SoftPerk(title: "Complimentary DoorDash DashPass", estValue: 60, note: "$0 delivery fees on eligible orders"),
                    SoftPerk(title: "10% Anniversary Points Boost", estValue: 15, note: "+0.1x bonus points on annual card spend"),
                    SoftPerk(title: "Primary Rental CDW & Trip Delay", estValue: 35, note: "Best $95-tier travel insurance")
                ]
            ),
            CardCatalogEntry(
                catalogId: "citi_strata_premier",
                name: "Citi Strata Premier® Card",
                issuer: "Citibank",
                network: "Mastercard",
                annualFee: 95,
                pointsProgram: "citi_typ",
                theme: .citiStrata,
                defaultSUB: SUBPreset(bonusAmount: 75000, bonusUnit: "Citi TYP", targetSpend: 4000, months: 4),
                multipliers: [
                    "dining": 3, "groceries": 3, "online_grocery": 3, "flights_direct": 3,
                    "hotels_direct": 3, "portal_travel": 10, "transit_rideshare": 1, "amazon": 1,
                    "gas_ev": 3, "phone_plan": 1, "streaming": 1, "drugstores": 1,
                    "costco_wholesale": 0, "apple_pay": 1, "other": 1
                ],
                highlights: "Uncapped 3x across Gas/EV, Direct Hotels, Flights, Groceries & Dining + $100 Annual Hotel Benefit.",
                perks: [
                    PerkDefinition(key: "citi_hotel_100", title: "Annual Hotel Benefit ($100/yr)", cadence: .annual, amount: 100, annualMax: 100, enrollmentRequired: false, summary: "$100 off a single hotel stay of $500+ (excl. taxes/fees) on CitiTravel.com per calendar year.")
                ],
                softPerks: [
                    SoftPerk(title: "Trip Delay & Lost Baggage Protection", estValue: 25, note: "World Elite Mastercard travel coverage")
                ]
            ),
            CardCatalogEntry(
                catalogId: "chase_freedom_unlimited",
                name: "Chase Freedom Unlimited®",
                issuer: "Chase",
                network: "Visa",
                annualFee: 0,
                pointsProgram: "chase_ur",
                theme: .freedom,
                defaultSUB: nil,
                multipliers: [
                    "dining": 3, "groceries": 1.5, "online_grocery": 1.5, "flights_direct": 1.5,
                    "hotels_direct": 1.5, "portal_travel": 5, "transit_rideshare": 1.5, "amazon": 1.5,
                    "gas_ev": 1.5, "phone_plan": 1.5, "streaming": 1.5, "drugstores": 3,
                    "costco_wholesale": 1.5, "apple_pay": 1.5, "other": 1.5
                ],
                highlights: "$0 fee earner: 3x Drugstores & Dining + 1.5x catch-all pooling directly into Sapphire Preferred Chase UR.",
                perks: [],
                softPerks: [
                    SoftPerk(title: "Chase UR Pooling Boost", estValue: 30, note: "Converts 1.5% into 1.5x Hyatt/Aeroplan points")
                ]
            ),
            CardCatalogEntry(
                catalogId: "chase_prime_visa",
                name: "Prime Visa",
                issuer: "Chase",
                network: "Visa",
                annualFee: 0,
                pointsProgram: "amazon_pts",
                theme: .primeVisa,
                defaultSUB: nil,
                multipliers: [
                    "dining": 2, "groceries": 1, "online_grocery": 5, "flights_direct": 1,
                    "hotels_direct": 1, "portal_travel": 5, "transit_rideshare": 2, "amazon": 5,
                    "gas_ev": 2, "phone_plan": 1, "streaming": 1, "drugstores": 1,
                    "costco_wholesale": 1, "apple_pay": 1, "other": 1
                ],
                highlights: "Uncapped 5% back at Amazon.com, Whole Foods Market, Amazon Fresh & Chase Travel with $0 annual fee.",
                perks: [
                    PerkDefinition(key: "prime_card_bonus_deals", title: "Prime Card Bonus (10%+ Deals)", cadence: .quarterly, amount: 25, annualMax: 100, enrollmentRequired: false, summary: "Check amazon.com/primecardbonus for rotating items earning 10%–20% back.")
                ],
                softPerks: [
                    SoftPerk(title: "Extended Warranty & Zero FX Fees", estValue: 15, note: "+1 year on eligible US warranties")
                ]
            ),
            CardCatalogEntry(
                catalogId: "apple_card",
                name: "Apple Card",
                issuer: "Goldman Sachs / Apple",
                network: "Mastercard",
                annualFee: 0,
                pointsProgram: "apple_cash",
                theme: .appleCard,
                defaultSUB: nil,
                multipliers: [
                    "dining": 2, "groceries": 2, "online_grocery": 2, "flights_direct": 2,
                    "hotels_direct": 2, "portal_travel": 2, "transit_rideshare": 3, "amazon": 1,
                    "gas_ev": 3, "phone_plan": 3, "streaming": 3, "drugstores": 3,
                    "costco_wholesale": 0, "apple_pay": 2, "other": 1
                ],
                highlights: "3% Daily Cash at Apple, Uber, Walgreens & Exxon + 2% Apple Pay + 0% APR Apple Installments.",
                perks: [],
                softPerks: [
                    SoftPerk(title: "0% APR Apple Monthly Installments", estValue: 25, note: "Interest-free Apple financing + 3% Daily Cash")
                ]
            ),
            CardCatalogEntry(
                catalogId: "discover_it",
                name: "Discover it® Cash Back",
                issuer: "Discover",
                network: "Discover",
                annualFee: 0,
                pointsProgram: "discover_cb",
                theme: .discover,
                defaultSUB: nil,
                multipliers: [
                    "dining": 1, "groceries": 1, "online_grocery": 1, "flights_direct": 1,
                    "hotels_direct": 1, "portal_travel": 1, "transit_rideshare": 1, "amazon": 5,
                    "gas_ev": 1, "phone_plan": 1, "streaming": 1, "drugstores": 1,
                    "costco_wholesale": 0, "apple_pay": 1, "other": 1
                ],
                highlights: "5% quarterly rotating bonus categories up to $1,500/qtr ($75 max cashback/quarter, activation required).",
                perks: [
                    PerkDefinition(key: "discover_5pct_qtr", title: "5% Quarterly Category Activation ($75 max)", cadence: .quarterly, amount: 75, annualMax: 300, enrollmentRequired: true, summary: "Activate quarterly 5% bonus category (up to $1,500 spend).")
                ],
                softPerks: []
            ),
            CardCatalogEntry(
                catalogId: "wf_bilt",
                name: "Bilt Mastercard® (Wells Fargo)",
                issuer: "Wells Fargo / Bilt",
                network: "Mastercard",
                annualFee: 0,
                pointsProgram: "bilt_pts",
                theme: .bilt,
                defaultSUB: nil,
                multipliers: [
                    "dining": 3, "groceries": 1, "online_grocery": 1, "flights_direct": 2,
                    "hotels_direct": 2, "portal_travel": 2, "transit_rideshare": 2, "amazon": 1,
                    "gas_ev": 1, "phone_plan": 1, "streaming": 1, "drugstores": 1,
                    "costco_wholesale": 0, "apple_pay": 1, "other": 1
                ],
                highlights: "1x on Rent without fees (with 5+ txs/cycle) + Rent Day 2x on the 1st + World of Hyatt/Alaska/JAL 1:1 transfers.",
                perks: [
                    PerkDefinition(key: "bilt_rent_day", title: "Rent Day (1st of Month) & 5-Tx Check", cadence: .monthly, amount: 25, annualMax: 300, enrollmentRequired: false, summary: "Double points on the 1st of the month + complete 5 transactions per cycle.")
                ],
                softPerks: [
                    SoftPerk(title: "$800 Cell Protection & Primary Auto CDW", estValue: 50, note: "Elite $0-fee protections")
                ]
            ),
            CardCatalogEntry(
                catalogId: "wf_autograph",
                name: "Wells Fargo Autograph℠",
                issuer: "Wells Fargo",
                network: "Visa",
                annualFee: 0,
                pointsProgram: "wf_rewards",
                theme: .wfRed,
                defaultSUB: SUBPreset(bonusAmount: 20000, bonusUnit: "WF Rewards", targetSpend: 1000, months: 3),
                multipliers: [
                    "dining": 3, "groceries": 1, "online_grocery": 1, "flights_direct": 3,
                    "hotels_direct": 3, "portal_travel": 3, "transit_rideshare": 3, "amazon": 1,
                    "gas_ev": 3, "phone_plan": 3, "streaming": 3, "drugstores": 1,
                    "costco_wholesale": 1, "apple_pay": 1, "other": 1
                ],
                highlights: "Broad uncapped 3x on Dining, Travel, Gas, Transit, Streaming & Phone Plans with $0 annual fee.",
                perks: [],
                softPerks: [SoftPerk(title: "$600 Cell Phone Protection", estValue: 35, note: "$25 deductible")]
            ),
            CardCatalogEntry(
                catalogId: "amex_platinum",
                name: "The Platinum Card® from Amex",
                issuer: "American Express",
                network: "Amex",
                annualFee: 695,
                pointsProgram: "amex_mr",
                theme: .platinum,
                defaultSUB: SUBPreset(bonusAmount: 150000, bonusUnit: "Amex MR", targetSpend: 8000, months: 6),
                multipliers: [
                    "dining": 1, "groceries": 1, "online_grocery": 1, "flights_direct": 5,
                    "hotels_direct": 1, "portal_travel": 5, "transit_rideshare": 1, "amazon": 1,
                    "gas_ev": 1, "phone_plan": 1, "streaming": 1, "drugstores": 1,
                    "costco_wholesale": 0, "apple_pay": 1, "other": 1
                ],
                highlights: "5x Direct Flights + Centurion Lounges + $200 Hotel, $200 Airline, $200 Uber, $240 Digital & $100 Saks credits.",
                perks: [
                    PerkDefinition(key: "plat_uber", title: "Uber Cash ($15/mo)", cadence: .monthly, amount: 15, annualMax: 200, enrollmentRequired: false, summary: "$15/mo Uber Cash ($35 in Dec)."),
                    PerkDefinition(key: "plat_digital", title: "Digital Entertainment ($20/mo)", cadence: .monthly, amount: 20, annualMax: 240, enrollmentRequired: true, summary: "Disney+, Hulu, NYT, WSJ, Peacock, YouTube."),
                    PerkDefinition(key: "plat_saks", title: "Saks Fifth Avenue ($50 Semi-Annual)", cadence: .semiAnnual, amount: 50, annualMax: 100, enrollmentRequired: true, summary: "$50 Jan–Jun & $50 Jul–Dec at Saks."),
                    PerkDefinition(key: "plat_airline", title: "Airline Incidental Credit ($200/yr)", cadence: .annual, amount: 200, annualMax: 200, enrollmentRequired: true, summary: "Up to $200/yr incidental fees on selected airline."),
                    PerkDefinition(key: "plat_hotel", title: "FHR / Hotel Collection ($200/yr)", cadence: .annual, amount: 200, annualMax: 200, enrollmentRequired: false, summary: "Prepaid Fine Hotels + Resorts or Hotel Collection.")
                ],
                softPerks: [SoftPerk(title: "Centurion & Delta SkyClub Lounges", estValue: 250, note: "Global lounge access")]
            )
        ]
        return Dictionary(uniqueKeysWithValues: list.map { ($0.catalogId, $0) })
    }()

    static let sortedCatalogPresets: [CardCatalogEntry] = [
        "discover_it", "wf_bilt", "wf_autograph", "amex_platinum",
        "amex_gold", "cap1_venture_x", "chase_sapphire_preferred",
        "citi_strata_premier", "chase_freedom_unlimited", "chase_prime_visa", "apple_card"
    ].compactMap { cards[$0] }

    static let transferPartners: [TransferPartner] = [
        TransferPartner(id: "flying_blue", name: "Air France / KLM Flying Blue", code: "AF/KL", alliance: "SkyTeam", ratios: ["amex_mr": 1, "chase_ur": 1, "cap1_miles": 1, "citi_typ": 1, "bilt_pts": 1], sweetSpot: "20k–25k Econ / 50k–60k Biz US ↔ Europe (+ monthly 25% Promo Rewards)"),
        TransferPartner(id: "virgin_atlantic", name: "Virgin Atlantic Flying Club", code: "VS", alliance: "SkyTeam + ANA", ratios: ["amex_mr": 1, "chase_ur": 1, "cap1_miles": 1, "citi_typ": 1, "bilt_pts": 1], sweetSpot: "52.5k–72.5k ANA Business Class US ↔ Tokyo, or 29k+ Biz to London"),
        TransferPartner(id: "british_avios", name: "British Airways / Qatar Avios", code: "BA/QR", alliance: "Oneworld", ratios: ["amex_mr": 1, "chase_ur": 1, "cap1_miles": 1, "citi_typ": 1, "bilt_pts": 1], sweetSpot: "70k Qatar Qsuites US ↔ Doha; short-haul JAL inside Japan from 7.5k"),
        TransferPartner(id: "cathay_asia_miles", name: "Cathay Pacific Asia Miles", code: "CX", alliance: "Oneworld", ratios: ["amex_mr": 1, "cap1_miles": 1, "citi_typ": 1, "bilt_pts": 1], sweetSpot: "84k–115k Cathay Business Class US ↔ Hong Kong / Seoul / Tokyo"),
        TransferPartner(id: "aeroplan", name: "Air Canada Aeroplan", code: "AC", alliance: "Star Alliance", ratios: ["amex_mr": 1, "chase_ur": 1, "cap1_miles": 1, "bilt_pts": 1], sweetSpot: "60k–70k Biz to Europe; 75k–87.5k EVA/ANA/Singapore Biz US ↔ Asia"),
        TransferPartner(id: "avianca_lifemiles", name: "Avianca LifeMiles", code: "AV", alliance: "Star Alliance", ratios: ["amex_mr": 1, "cap1_miles": 1, "citi_typ": 1, "bilt_pts": 1], sweetSpot: "63k–80k Star Alliance Business Class with $0 carrier surcharges"),
        TransferPartner(id: "singapore", name: "Singapore KrisFlyer", code: "SQ", alliance: "Star Alliance", ratios: ["amex_mr": 1, "chase_ur": 1, "cap1_miles": 1, "citi_typ": 1], sweetSpot: "81k Biz JFK ↔ Frankfurt or 107k nonstop US ↔ Singapore"),
        TransferPartner(id: "hyatt", name: "World of Hyatt", code: "HYATT", alliance: "Hotels", ratios: ["chase_ur": 1, "bilt_pts": 1], sweetSpot: "2.0¢–3.5¢/pt hotel sweet spot: 12k–25k city hotels, 35k–45k Park Hyatt Tokyo/NYC"),
        TransferPartner(id: "choice", name: "Choice Privileges (1:2 Citi!)", code: "CHOICE", alliance: "Hotels", ratios: ["citi_typ": 2, "amex_mr": 1, "cap1_miles": 1, "wf_rewards": 2], sweetSpot: "Citi Strata transfers 1:2! Book Tokyo Comfort Hotels for 4k Citi pts/nt or Nordic luxury stays"),
        TransferPartner(id: "ana", name: "ANA Mileage Club", code: "NH", alliance: "Star Alliance", ratios: ["amex_mr": 1], sweetSpot: "100k–110k ROUND-TRIP Business Class US ↔ Japan in 'The Room'"),
        TransferPartner(id: "united", name: "United MileagePlus", code: "UA", alliance: "Star Alliance", ratios: ["chase_ur": 1, "bilt_pts": 1], sweetSpot: "Free changes/cancellations + Excursionist Perk + 80k–100k Polaris saver")
    ]
}
