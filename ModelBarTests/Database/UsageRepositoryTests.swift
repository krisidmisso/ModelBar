import Foundation
import Testing
@testable import ModelBar

@Suite("UsageRepository")
struct UsageRepositoryTests {

    private func withRepository(_ body: (UsageRepository, Database) async throws -> Void) async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        try await body(UsageRepository(database: database), database)
    }

    @Test("Round-trips every record field")
    func roundTripsFields() async throws {
        try await withRepository { repository, _ in
            let record = makeRecord(
                costType: .calculated,
                costUSD: Decimal(string: "0.000123")!
            )
            try await repository.insert(record)
            let records = try await repository.allRecords()

            #expect(records == [record])
        }
    }

    @Test("Stores cost as canonical decimal text, not a float")
    func storesCostAsText() async throws {
        try await withRepository { _, database in
            let repository = UsageRepository(database: database)
            try await repository.insert(makeRecord(costUSD: Decimal(string: "0.000123")!))

            let rows = try await database.query("SELECT cost_usd FROM usage_records")

            #expect(try rows.first?.text("cost_usd") == "0.000123")
        }
    }

    @Test("Keeps unknown cost as null")
    func unknownCostStaysNull() async throws {
        try await withRepository { repository, database in
            try await repository.insert(
                makeRecord(sourceRecordID: "unknown-cost", costType: .unknown, costUSD: nil)
            )

            let rows = try await database.query(
                "SELECT cost_usd, cost_type FROM usage_records"
            )
            #expect(try rows.first?.value("cost_usd") == .null)
            #expect(try rows.first?.text("cost_type") == "unknown")

            let records = try await repository.allRecords()
            #expect(records.first?.costUSD == nil)
        }
    }

    @Test("Filters records in a half-open date range")
    func filtersByDateRange() async throws {
        try await withRepository { repository, _ in
            let early = makeRecord(timestamp: Date(timeIntervalSince1970: 1_000), sourceRecordID: "early")
            let middle = makeRecord(timestamp: Date(timeIntervalSince1970: 2_000), sourceRecordID: "middle")
            let late = makeRecord(timestamp: Date(timeIntervalSince1970: 3_000), sourceRecordID: "late")
            try await repository.insert([early, middle, late])

            let records = try await repository.records(
                from: Date(timeIntervalSince1970: 1_500),
                to: Date(timeIntervalSince1970: 2_500)
            )

            #expect(records.map(\.sourceRecordID) == ["middle"])
        }
    }

    @Test("Rejects a duplicate dedupe key")
    func rejectsDuplicateRecord() async throws {
        try await withRepository { repository, _ in
            let record = makeRecord(sourceRecordID: "dup")
            try await repository.insert(record)

            await #expect(throws: DatabaseError.duplicateRecord("openai|dup")) {
                try await repository.insert(record)
            }
            let count = try await repository.recordCount()
            #expect(count == 1)
        }
    }

    @Test("Bulk insert rejects duplicates without inserting any record")
    func bulkInsertIsAtomic() async throws {
        try await withRepository { repository, _ in
            let first = makeRecord(sourceRecordID: "bulk-1")
            let duplicate = makeRecord(sourceRecordID: "bulk-1")

            await #expect(throws: DatabaseError.duplicateRecord("openai|bulk-1")) {
                try await repository.insert([first, duplicate])
            }
            let count = try await repository.recordCount()
            #expect(count == 0)
        }
    }

    @Test("Deletes all usage records")
    func deletesAll() async throws {
        try await withRepository { repository, _ in
            try await repository.insert([
                makeRecord(sourceRecordID: "one"),
                makeRecord(sourceRecordID: "two"),
            ])
            try await repository.deleteAll()

            let count = try await repository.recordCount()
            #expect(count == 0)
        }
    }
}
