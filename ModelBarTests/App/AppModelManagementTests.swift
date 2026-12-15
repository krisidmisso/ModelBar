import Foundation
import Testing
@testable import ModelBar

@MainActor
@Suite("AppModel management")
struct AppModelManagementTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 2
        return calendar
    }

    private var now: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 15
        components.hour = 18
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return calendar.date(from: components)!
    }

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func expectedSampleCount() throws -> Int {
        try SampleUsageGenerator(referenceDate: now, calendar: calendar).records().count
    }

    private func makeModel(_ database: Database) -> AppModel {
        AppModel(
            database: database,
            sampleDataSeeder: SampleDataSeeder(database: database, calendar: calendar, now: now)
        )
    }

    @Test("Deleting sample data clears sample rows, the marker, and loaded usage")
    func deleteSampleData() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = makeModel(database)
        await model.start()
        #expect(!model.usageRecords.isEmpty)

        await model.deleteSampleData()

        let usage = UsageRepository(database: database)
        #expect(try await usage.sampleRecordCount() == 0)
        #expect(try await usage.recordCount() == 0)
        #expect(
            try await MetadataRepository(database: database)
                .value(forKey: SampleDataSeeder.versionKey) == nil
        )
        #expect(model.usageRecords.isEmpty)
        #expect(model.summary.recordCount == 0)
        #expect(model.lastError == nil)
    }

    @Test("Resetting sample data regenerates a fresh set of rows")
    func resetSampleData() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = makeModel(database)
        await model.start()
        let expected = try expectedSampleCount()

        await model.resetSampleData()

        let usage = UsageRepository(database: database)
        #expect(try await usage.sampleRecordCount() == expected)
        #expect(
            try await MetadataRepository(database: database)
                .value(forKey: SampleDataSeeder.versionKey)
                == String(SampleDataSeeder.version)
        )
        #expect(model.usageRecords.count == expected)
        #expect(!model.usageRecords.isEmpty)
        #expect(model.lastError == nil)
    }

    @Test("Deleting all usage keeps the marker so a relaunch does not reseed")
    func deleteAllUsage() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = makeModel(database)
        await model.start()

        await model.deleteAllUsage()

        #expect(try await UsageRepository(database: database).recordCount() == 0)
        #expect(model.usageRecords.isEmpty)

        let relaunched = makeModel(database)
        await relaunched.start()
        #expect(relaunched.usageRecords.isEmpty)
        #expect(relaunched.summary.recordCount == 0)
    }

    @Test("Budgets save, reload, and delete through the model")
    func budgetPersistence() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(database: database)
        await model.start()

        let budget = try Budget(period: .monthly, limitUSD: decimal("50"))
        await model.saveBudget(budget)

        #expect(model.budgets == [budget])

        let reloaded = AppModel(database: database)
        await reloaded.start()
        #expect(reloaded.budgets == [budget])

        await model.deleteBudget(id: budget.id)
        #expect(model.budgets.isEmpty)
        #expect(try await BudgetRepository(database: database).budgets().isEmpty)
    }

    @Test("Settings for discovery, refresh, and appearance round-trip")
    func settingsRoundTrip() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(database: database)
        await model.start()

        let updated = AppSettings(
            menuBarDisplayMode: .both,
            automaticDiscoveryEnabled: false,
            refreshInterval: .oneHour,
            appearance: .dark,
            currencyCode: "USD"
        )
        await model.updateSettings(updated)

        #expect(model.settings == updated)
        let persisted = try await SettingsRepository(database: database).load()
        #expect(persisted == updated)
    }
}
