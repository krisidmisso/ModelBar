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

    init(
        automaticDiscoveryEnabled: Bool = true,
        refreshInterval: RefreshInterval = .fifteenMinutes,
        appearance: AppearanceMode = .system,
        currencyCode: String = "USD"
    ) {
        self.automaticDiscoveryEnabled = automaticDiscoveryEnabled
        self.refreshInterval = refreshInterval
        self.appearance = appearance
        self.currencyCode = currencyCode
    }
}
