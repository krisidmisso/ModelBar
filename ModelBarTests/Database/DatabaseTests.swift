import Foundation
import Testing
@testable import ModelBar

@Suite("Database")
struct DatabaseTests {

    @Test("Creates every schema v1 table and records the migration")
    func createsSchema() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        let tables = try await database.query(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"
        ).compactMap { try $0.optionalText("name") }

        for expected in [
            "app_metadata",
            "app_settings",
            "budgets",
            "integrations",
            "schema_migrations",
            "usage_records",
        ] {
            #expect(tables.contains(expected))
        }

        let versions = try await database.query(
            "SELECT version FROM schema_migrations ORDER BY version"
        ).map { try $0.int64("version") }
        #expect(versions == [1])
    }

    @Test("Reopening applies no duplicate migrations")
    func migrationIsIdempotent() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }

        let first = try await testDatabase.open()
        let firstAppliedAt = try await first.query(
            "SELECT applied_at FROM schema_migrations WHERE version = 1"
        ).first?.int64("applied_at")
        try await first.close()

        let second = try await testDatabase.reopen()
        let rows = try await second.query(
            "SELECT version, applied_at FROM schema_migrations ORDER BY version"
        )

        #expect(rows.count == 1)
        #expect(try rows[0].int64("version") == 1)
        #expect(try rows[0].int64("applied_at") == firstAppliedAt)
    }

    @Test("Applies migrations in version order regardless of input order")
    func migratesInVersionOrder() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }

        let second = Migration(version: 2, statements: [
            "INSERT INTO app_metadata (key, value) VALUES ('migration_v2', 'ok');",
        ])
        let database = try await testDatabase.open(migrations: [second] + SchemaMigrations.v1)

        let versions = try await database.query(
            "SELECT version FROM schema_migrations ORDER BY version"
        ).map { try $0.int64("version") }
        #expect(versions == [1, 2])

        let marker = try await database.query(
            "SELECT value FROM app_metadata WHERE key = 'migration_v2'"
        ).first?.text("value")
        #expect(marker == "ok")
    }

    @Test("Reopening preserves inserted rows")
    func reopenPreservesData() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }

        let first = try await testDatabase.open()
        let repository = UsageRepository(database: first)
        let record = makeRecord(sourceRecordID: "persisted", costUSD: Decimal(string: "0.000123")!)
        try await repository.insert(record)
        try await first.close()

        let second = try await testDatabase.reopen()
        let reopenedRepository = UsageRepository(database: second)
        let records = try await reopenedRepository.allRecords()

        #expect(records.count == 1)
        #expect(records[0].sourceRecordID == "persisted")
        #expect(records[0].costUSD == Decimal(string: "0.000123")!)
    }

    @Test("Reports an open failure for an unusable path")
    func rejectsUnusablePath() async {
        do {
            _ = try Database(path: "/nonexistent-modelbar-directory/modelbar.sqlite")
            Issue.record("Expected opening an unusable path to fail")
        } catch {
            #expect(error is DatabaseError)
        }
    }
}

// MARK: - Fixtures

func makeRecord(
    timestamp: Date = Date(timeIntervalSince1970: 1_700_000_000),
    integrationID: String = "openai",
    sourceRecordID: String? = "source-1",
    costType: CostType = .calculated,
    costUSD: Decimal? = Decimal(string: "0.42")!
) -> UsageRecord {
    try! UsageRecord(
        timestamp: timestamp,
        provider: "openai",
        application: nil,
        agent: nil,
        model: "gpt-5",
        project: "demo",
        sessionID: "session-1",
        inputTokens: 100,
        outputTokens: 50,
        cachedInputTokens: 25,
        cacheCreationTokens: 5,
        reasoningTokens: 10,
        costUSD: costUSD,
        costType: costType,
        source: .mock,
        externalRequestID: "req-1",
        integrationID: integrationID,
        sourceRecordID: sourceRecordID,
        collectedAt: Date(timeIntervalSince1970: 1_700_000_100),
        reconciliationStatus: .unmatched,
        reconciledWithID: nil,
        currencyCode: "USD",
        pricingRuleID: "openai-gpt-5-v1",
        pricingEffectiveDate: Date(timeIntervalSince1970: 1_699_000_000)
    )
}
