import Foundation
import Testing
@testable import ModelBar

@Suite("SampleDataSeeder")
struct SampleDataSeederTests {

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

    @Test("Seeds once, tags every usage row as sample, and records the version")
    func seedsOnceAndTagsRows() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let seeder = SampleDataSeeder(database: database, calendar: calendar, now: now)
        let expectedCount = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records().count

        let didSeed = try await seeder.seedIfNeeded()

        #expect(didSeed)
        let usage = UsageRepository(database: database)
        #expect(try await usage.recordCount() == expectedCount)
        #expect(try await usage.sampleRecordCount() == expectedCount)
        #expect(
            try await MetadataRepository(database: database)
                .value(forKey: SampleDataSeeder.versionKey)
                == String(SampleDataSeeder.version)
        )
    }

    @Test("A second seed is a no-op")
    func secondSeedIsNoOp() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let seeder = SampleDataSeeder(database: database, calendar: calendar, now: now)
        let expectedCount = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records().count

        #expect(try await seeder.seedIfNeeded())
        let seededAgain = try await seeder.seedIfNeeded()

        #expect(!seededAgain)
        #expect(try await UsageRepository(database: database).recordCount() == expectedCount)
    }

    @Test("Reopening the database does not duplicate sample rows")
    func relaunchDoesNotDuplicate() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let seeder = SampleDataSeeder(database: database, calendar: calendar, now: now)
        let expectedCount = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records().count
        #expect(try await seeder.seedIfNeeded())
        await database.close()

        let reopened = try await testDatabase.reopen()
        let relaunchedSeeder = SampleDataSeeder(database: reopened, calendar: calendar, now: now)
        let didSeed = try await relaunchedSeeder.seedIfNeeded()

        #expect(!didSeed)
        #expect(try await UsageRepository(database: reopened).recordCount() == expectedCount)
    }

    @Test("Persists the shared-request pair with reconciliation metadata")
    func persistsDuplicatePair() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let seeder = SampleDataSeeder(database: database, calendar: calendar, now: now)
        try await seeder.seedIfNeeded()

        let records = try await UsageRepository(database: database).allRecords()
        let pair = records.filter { $0.externalRequestID == "sample-shared-001" }
        #expect(pair.count == 2)

        let primary = try #require(pair.first { $0.application == "cursor" })
        let duplicate = try #require(pair.first { $0.application == "claude-code" })
        #expect(primary.provider == nil)
        #expect(primary.reconciliationStatus == .matched)
        #expect(duplicate.reconciliationStatus == .confirmedDuplicate)
        #expect(primary.reconciledWithID == duplicate.id)
        #expect(duplicate.reconciledWithID == primary.id)
    }

    @Test("Seeded summaries match aggregation of the persisted records")
    func summaryMatchesPersistence() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let seeder = SampleDataSeeder(database: database, calendar: calendar, now: now)
        try await seeder.seedIfNeeded()

        let records = try await UsageRepository(database: database).allRecords()
        let summary = try UsageAggregationService().summarize(records)
        let duplicateCount = records.filter { $0.reconciliationStatus == .confirmedDuplicate }.count

        #expect(duplicateCount == 1)
        #expect(summary.recordCount == records.count - duplicateCount)
        #expect(summary.knownCostUSD > 0)
        #expect(summary.inputTokens > 0)
        #expect(summary.outputTokens > 0)
        #expect(summary.unknownCostRecordCount > 0)
    }
}
