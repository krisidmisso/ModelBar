import Foundation
import Testing
@testable import ModelBar

@Suite("Budget")
struct BudgetTests {

    @Test("Accepts a positive limit for every period")
    func positiveLimits() throws {
        for period in BudgetPeriod.allCases {
            let budget = try Budget(period: period, limitUSD: Decimal(string: "25.00")!)

            #expect(budget.period == period)
            #expect(budget.limitUSD == Decimal(string: "25.00")!)
            #expect(budget.providerID == nil)
        }
    }

    @Test("Provider-specific budgets carry the provider identifier")
    func providerBudget() throws {
        let budget = try Budget(
            period: .monthly,
            providerID: "openai",
            limitUSD: Decimal(string: "100")!
        )

        #expect(budget.providerID == "openai")
    }

    @Test("Rejects a zero or negative limit")
    func rejectsNonPositiveLimit() {
        #expect(throws: BudgetError.invalidLimit) {
            _ = try Budget(period: .daily, limitUSD: 0)
        }
        #expect(throws: BudgetError.invalidLimit) {
            _ = try Budget(period: .weekly, limitUSD: Decimal(string: "-5")!)
        }
    }

    @Test("Periods are daily, weekly, and monthly")
    func periods() {
        #expect(BudgetPeriod.allCases == [.daily, .weekly, .monthly])
    }

    @Test("Round-trips through Codable preserving Decimal precision")
    func codableRoundTrip() throws {
        let budget = try Budget(
            period: .monthly,
            providerID: "anthropic",
            limitUSD: Decimal(string: "42.123456")!
        )

        let data = try JSONEncoder().encode(budget)
        let decoded = try JSONDecoder().decode(Budget.self, from: data)

        #expect(decoded == budget)
        #expect(decoded.limitUSD == Decimal(string: "42.123456")!)
    }
}
