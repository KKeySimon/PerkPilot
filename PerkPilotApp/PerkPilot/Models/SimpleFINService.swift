import Foundation

// MARK: - SimpleFIN Bridge v1 Wire Models

struct SimpleFINAccountSet: Codable {
    let errors: [String]?
    let accounts: [SimpleFINAccount]?
}

struct SimpleFINOrg: Codable {
    let domain: String?
    let name: String?
    let url: String?
    let id: String?
}

struct SimpleFINAccount: Codable {
    let org: SimpleFINOrg?
    let id: String
    let name: String
    let currency: String?
    let balance: String
    let availableBalance: String?
    let balanceDate: Int?
    let transactions: [SimpleFINTransaction]?

    enum CodingKeys: String, CodingKey {
        case org, id, name, currency, balance, transactions
        case availableBalance = "available-balance"
        case balanceDate = "balance-date"
    }
}

struct SimpleFINTransaction: Codable {
    let id: String
    let posted: Int?
    let amount: String
    let description: String?
    let payee: String?
    let memo: String?
    let transactedAt: Int?
    let pending: Bool?

    enum CodingKeys: String, CodingKey {
        case id, posted, amount, description, payee, memo, pending
        case transactedAt = "transacted_at"
    }
}

enum SimpleFINError: LocalizedError {
    case invalidToken
    case claimFailed(Int)
    case invalidAccessURL
    case unauthorized
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidToken:
            return "Invalid SimpleFIN Setup Token. Copy a fresh token from SimpleFIN Bridge."
        case .claimFailed(let code):
            if code == 403 {
                return "This Setup Token was already claimed (tokens are single-use). Create a new Setup Token in SimpleFIN Bridge."
            }
            return "Could not claim Setup Token (HTTP \(code))."
        case .invalidAccessURL:
            return "Stored SimpleFIN Access URL is malformed."
        case .unauthorized:
            return "SimpleFIN access was revoked or expired (HTTP 403). Reconnect with a new Setup Token."
        case .httpError(let code):
            return "SimpleFIN sync returned HTTP \(code)."
        }
    }
}

// MARK: - SimpleFIN Protocol v1 Client

enum SimpleFINService {
    private static let longSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 120
        cfg.timeoutIntervalForResource = 180
        return URLSession(configuration: cfg)
    }()

    /// Exchanges a Base64 SimpleFIN Setup Token (or accepts a direct https://user:pass@... Access URL)
    /// and returns the permanent Access URL.
    static func claimAccessURL(from input: String) async throws -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SimpleFINError.invalidToken }

        if trimmed.hasPrefix("https://") && trimmed.contains("@") {
            return trimmed
        }

        var b64 = trimmed
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 {
            b64 += String(repeating: "=", count: 4 - rem)
        }

        guard let decodedData = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
              let claimURLStr = String(data: decodedData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              claimURLStr.hasPrefix("https://"),
              let claimURL = URL(string: claimURLStr) else {
            throw SimpleFINError.invalidToken
        }

        var req = URLRequest(url: claimURL)
        req.httpMethod = "POST"
        req.httpBody = Data()
        req.setValue("0", forHTTPHeaderField: "Content-Length")
        req.timeoutInterval = 60

        let (data, resp) = try await longSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200,
              let accessURL = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              accessURL.hasPrefix("https://") else {
            throw SimpleFINError.claimFailed(status)
        }

        return accessURL
    }

    /// Stage 1: Fast account & balance discovery (`balances-only=1`) so all cards (including Discover/WF)
    /// load in a few seconds without waiting on heavy multi-account transaction scraping.
    static func fetchBalancesOnly(accessURLString: String) async throws -> SimpleFINAccountSet {
        try await performAccountsRequest(
            accessURLString: accessURLString,
            queryItems: [URLQueryItem(name: "balances-only", value: "1")]
        )
    }

    /// Stage 2: Targeted transaction fetch ONLY for Simon's selected `accountIds`, avoiding timeouts
    /// on large shared SimpleFIN accounts.
    static func fetchTransactions(
        accessURLString: String,
        accountIds: [String],
        daysBack: Int = 35
    ) async throws -> SimpleFINAccountSet {
        let startEpoch = Int(Date().timeIntervalSince1970) - (min(daysBack, 60) * 86400)
        var items: [URLQueryItem] = [
            URLQueryItem(name: "start-date", value: String(startEpoch)),
            URLQueryItem(name: "pending", value: "1")
        ]
        for aid in accountIds {
            items.append(URLQueryItem(name: "account", value: aid))
        }
        return try await performAccountsRequest(accessURLString: accessURLString, queryItems: items)
    }

    private static func performAccountsRequest(
        accessURLString: String,
        queryItems: [URLQueryItem]
    ) async throws -> SimpleFINAccountSet {
        guard var comps = URLComponents(string: accessURLString),
              let user = comps.user,
              let password = comps.password else {
            throw SimpleFINError.invalidAccessURL
        }

        comps.user = nil
        comps.password = nil
        let cleanPath = comps.path.hasSuffix("/") ? String(comps.path.dropLast()) : comps.path
        comps.path = cleanPath + "/accounts"
        comps.queryItems = queryItems

        guard let url = comps.url else {
            throw SimpleFINError.invalidAccessURL
        }

        let rawCreds = "\(user):\(password)"
        guard let credData = rawCreds.data(using: .utf8) else {
            throw SimpleFINError.invalidAccessURL
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Basic \(credData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 120

        let (data, resp) = try await longSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 {
            throw SimpleFINError.unauthorized
        }
        guard (200..<300).contains(status) else {
            throw SimpleFINError.httpError(status)
        }

        return try JSONDecoder().decode(SimpleFINAccountSet.self, from: data)
    }
}
