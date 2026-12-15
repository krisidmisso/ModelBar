import Foundation

/// Declares which usage data an integration can actually provide.
///
/// Capabilities default to `false`: an integration never claims support it has
/// not explicitly implemented, and detection alone implies nothing.
nonisolated struct UsageCapabilities: Codable, Hashable, Sendable {
    let supportsLiveUsage: Bool
    let supportsHistoricalUsage: Bool
    let supportsTokenBreakdown: Bool
    let supportsActualCost: Bool
    let supportsSubscriptionLimits: Bool
    let supportsProjectAttribution: Bool
    let supportsSessionAttribution: Bool

    init(
        supportsLiveUsage: Bool = false,
        supportsHistoricalUsage: Bool = false,
        supportsTokenBreakdown: Bool = false,
        supportsActualCost: Bool = false,
        supportsSubscriptionLimits: Bool = false,
        supportsProjectAttribution: Bool = false,
        supportsSessionAttribution: Bool = false
    ) {
        self.supportsLiveUsage = supportsLiveUsage
        self.supportsHistoricalUsage = supportsHistoricalUsage
        self.supportsTokenBreakdown = supportsTokenBreakdown
        self.supportsActualCost = supportsActualCost
        self.supportsSubscriptionLimits = supportsSubscriptionLimits
        self.supportsProjectAttribution = supportsProjectAttribution
        self.supportsSessionAttribution = supportsSessionAttribution
    }
}
