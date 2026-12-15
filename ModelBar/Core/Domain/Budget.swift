import Foundation

nonisolated enum BudgetError: Error, Equatable, Sendable {
    case invalidLimit
}

/// How often a budget's window resets.
nonisolated enum BudgetPeriod: String, Codable, CaseIterable, Sendable {
    case daily
    case weekly
    case monthly
}

/// A spending limit for one period.
///
/// `providerID == nil` is an overall budget; a non-nil value scopes the budget
/// to that provider.
nonisolated struct Budget: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let period: BudgetPeriod
    let providerID: String?
    let limitUSD: Decimal

    init(
        id: UUID = UUID(),
        period: BudgetPeriod,
        providerID: String? = nil,
        limitUSD: Decimal
    ) throws {
        guard limitUSD > 0 else {
            throw BudgetError.invalidLimit
        }
        self.id = id
        self.period = period
        self.providerID = providerID
        self.limitUSD = limitUSD
    }
}
