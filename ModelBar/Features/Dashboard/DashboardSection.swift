import Foundation

/// Top-level destinations in the ModelBar dashboard.
///
/// Agents are a first-class section because providers, applications, and
/// agents are separate integration categories, not sub-kinds of each other.
nonisolated enum DashboardSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview
    case providers
    case applications
    case agents
    case history
    case budgets
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .providers: "Providers"
        case .applications: "Applications"
        case .agents: "Agents"
        case .history: "Usage History"
        case .budgets: "Budgets"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .providers: "cloud"
        case .applications: "macwindow"
        case .agents: "cpu"
        case .history: "clock.arrow.circlepath"
        case .budgets: "target"
        case .settings: "gearshape"
        }
    }
}
