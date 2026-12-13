import Foundation

/// Shared, presentation-ready view of the known integrations.
///
/// Providers, applications, agents, breakdowns, and history all resolve stable
/// integration identifiers through this one type, so display names stay
/// consistent and a missing integration never crashes a screen.
nonisolated struct IntegrationList: Sendable {
    let integrations: [Integration]

    init(integrations: [Integration]) {
        self.integrations = integrations
    }

    func items(for category: IntegrationCategory) -> [Integration] {
        integrations
            .filter { $0.category == category }
            .sorted { lhs, rhs in
                if lhs.displayName != rhs.displayName {
                    return lhs.displayName < rhs.displayName
                }
                return lhs.id < rhs.id
            }
    }

    func integration(withID id: String) -> Integration? {
        integrations.first { $0.id == id }
    }

    /// Resolves a stable identifier to a display name, falling back to the raw
    /// identifier when the integration is no longer known.
    func displayName(for id: String?) -> String {
        guard let id else { return "Unattributed" }
        return integration(withID: id)?.displayName ?? id
    }
}
