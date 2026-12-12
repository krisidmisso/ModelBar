import Foundation
import Testing
@testable import ModelBar

@Suite("BudgetRepository")
struct BudgetRepositoryTests {

    @Test("Saves and lists global and provider budgets")
    func savesAndLists() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = BudgetRepository(database: try await testDatabase.open())

        let global = try Budget(period: .monthly, limitUSD: Decimal(string: "100.00")!)
        let provider = try Budget(
            period: .daily,
            providerID: "openai",
            limitUSD: Decimal(string: "5.123456")!
        )
        try await repository.save(global)
        try await repository.save(provider)

        let budgets = try await repository.budgets()

        #expect(budgets.count == 2)
        #expect(budgets.contains(global))
        #expect(budgets.contains(provider))
    }

    @Test("Upsert updates the same budget identifier")
    func upsertUpdates() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = BudgetRepository(database: try await testDatabase.open())

        let id = UUID()
        let original = try Budget(id: id, period: .weekly, limitUSD: 10)
        let updated = try Budget(id: id, period: .monthly, limitUSD: Decimal(string: "20.50")!)

        try await repository.save(original)
        try await repository.save(updated)

        let budgets = try await repository.budgets()
        #expect(budgets.count == 1)
        #expect(budgets.first == updated)
        #expect(budgets.first?.limitUSD == Decimal(string: "20.50")!)
    }

    @Test("Deletes one budget without touching the others")
    func deletesOne() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = BudgetRepository(database: try await testDatabase.open())

        let keep = try Budget(period: .daily, limitUSD: 1)
        let remove = try Budget(period: .monthly, limitUSD: 2)
        try await repository.save(keep)
        try await repository.save(remove)

        try await repository.delete(id: remove.id)

        let budgets = try await repository.budgets()
        #expect(budgets == [keep])
    }
}
