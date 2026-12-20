import Foundation

/// Top-level destinations in the ModelBar dashboard.
///
/// Integrations is a single section that groups providers, applications, and
/// agents so the menu stays compact while categories remain distinct.
nonisolated enum DashboardSection: String, CaseIterable, Identifiable, Hashable, Codable, Sendable {
    case overview
    case integrations
    case history
    case budgets
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .integrations: "Integrations"
        case .history: "Usage History"
        case .budgets: "Budgets"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .integrations: "square.stack.3d.up"
        case .history: "clock.arrow.circlepath"
        case .budgets: "target"
        case .settings: "gearshape"
        }
    }
}
