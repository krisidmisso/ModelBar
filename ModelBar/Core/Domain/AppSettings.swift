import Foundation

/// How often automatic refresh runs.
nonisolated enum RefreshInterval: Int, Codable, CaseIterable, Sendable {
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case thirtyMinutes = 1_800
    case oneHour = 3_600

    var seconds: Int { rawValue }
}

/// App-wide appearance preference.
nonisolated enum AppearanceMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark
}

/// User preferences persisted locally.
nonisolated struct AppSettings: Codable, Hashable, Sendable {
    var automaticDiscoveryEnabled: Bool
    var refreshInterval: RefreshInterval
    var appearance: AppearanceMode
    var currencyCode: String
    var diagnosticLogEnabled: Bool

    init(
        automaticDiscoveryEnabled: Bool = true,
        refreshInterval: RefreshInterval = .fifteenMinutes,
        appearance: AppearanceMode = .system,
        currencyCode: String = "USD",
        diagnosticLogEnabled: Bool = true
    ) {
        self.automaticDiscoveryEnabled = automaticDiscoveryEnabled
        self.refreshInterval = refreshInterval
        self.appearance = appearance
        self.currencyCode = currencyCode
        self.diagnosticLogEnabled = diagnosticLogEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case automaticDiscoveryEnabled
        case refreshInterval
        case appearance
        case currencyCode
        case diagnosticLogEnabled
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        automaticDiscoveryEnabled = try container.decode(Bool.self, forKey: .automaticDiscoveryEnabled)
        refreshInterval = try container.decode(RefreshInterval.self, forKey: .refreshInterval)
        appearance = try container.decode(AppearanceMode.self, forKey: .appearance)
        currencyCode = try container.decode(String.self, forKey: .currencyCode)
        diagnosticLogEnabled = try container.decodeIfPresent(Bool.self, forKey: .diagnosticLogEnabled) ?? true
    }
}
