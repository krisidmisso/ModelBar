import Foundation
import Testing
@testable import ModelBar

@MainActor
@Suite("AppModel sample data")
struct AppModelSampleDataTests {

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

    @Test("Start seeds sample data and exposes usage and summary")
    func startSeedsAndLoadsUsage() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let seeder = SampleDataSeeder(database: database, calendar: calendar, now: now)
        let model = AppModel(database: database, sampleDataSeeder: seeder)

        await model.start()

        #expect(!model.usageRecords.isEmpty)
        #expect(model.summary.recordCount > 0)
        #expect(model.summary.knownCostUSD > 0)
        #expect(model.menuBarLabel.contains("|"))
        #expect(model.menuBarLabel != "$0.00 | 0")
        #expect(model.lastError == nil)
    }

    @Test("A relaunch on the same database does not duplicate sample usage")
    func relaunchDoesNotDuplicate() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let first = AppModel(
            database: database,
            sampleDataSeeder: SampleDataSeeder(database: database, calendar: calendar, now: now)
        )
        await first.start()
        let firstCount = first.usageRecords.count
        let firstSpend = first.summary.knownCostUSD

        let second = AppModel(
            database: database,
            sampleDataSeeder: SampleDataSeeder(database: database, calendar: calendar, now: now)
        )
        await second.start()

        #expect(second.usageRecords.count == firstCount)
        #expect(second.summary.knownCostUSD == firstSpend)
    }
}
