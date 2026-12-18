import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeUsageExtractor")
struct OpenCodeUsageExtractorTests {
    private func extractor(
        databasePath: String,
        version: String = "2.5.1",
        fileExists: Bool = true
    ) -> OpenCodeUsageExtractor {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v\(version)\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: "db \(databasePath)\n", stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(stdout: "http://127.0.0.1:49374\n", stderr: "", exitCode: 0),
        ])
        let discovery = OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: fileExists ? [databasePath] : []),
            environment: ["OPENCODE_DB": databasePath]
        )
        return OpenCodeUsageExtractor(discovery: discovery)
    }

    @Test("Extracts a WAL session without touching source files")
    func extractsWALSessionWithoutTouchingSource() async throws {
        let fixture = try OpenCodeWALFixture()
        let before = try fixture.fileState()
        let shmBefore = try fixture.shmMetadata()

        let extracted = try await extractor(databasePath: fixture.databasePath).extract()

        #expect(extracted.granularity == .session)
        #expect(extracted.issues.isEmpty)
        let record = try #require(extracted.records.first)
        #expect(record.sourceRecordID == "wal-session")
        #expect(record.sessionID == "wal-session")
        #expect(record.integrationID == "opencode")
        #expect(record.costType == .providerReported)
        #expect(record.project == "project-1")
        #expect(record.model == "big-pickle")
        #expect(record.provider == "opencode")

        // Private fixture sentinels must never surface in mapped output.
        let rendered = String(describing: extracted.records) + String(describing: extracted.issues)
        for sentinel in ["SECRET_PROJECT_NAME", "SECRET_SLUG", "SECRET_TITLE", "SECRET_METADATA", "SECRET_CONVERSATION"] {
            #expect(!rendered.contains(sentinel))
        }

        #expect(try fixture.fileState() == before)
        #expect(try fixture.shmMetadata() == shmBefore)
    }

    @Test("Extracts a newer additive schema when all required columns are present")
    func extractsNewerAdditiveSchema() async throws {
        let fixture = try OpenCodeWALFixture(schemaVersion: 73)

        let extracted = try await extractor(
            databasePath: fixture.databasePath,
            version: "2.6.4"
        ).extract()

        let record = try #require(extracted.records.first)
        #expect(record.sourceRecordID == "wal-session")
        #expect(record.integrationID == "opencode")
    }

    @Test("Repeated extraction yields the same source record IDs")
    func repeatedExtractionIsStable() async throws {
        let fixture = try OpenCodeWALFixture()
        let extractor = extractor(databasePath: fixture.databasePath)

        let first = try await extractor.extract()
        let second = try await extractor.extract()

        #expect(first.records.map(\.sourceRecordID) == second.records.map(\.sourceRecordID))
        #expect(!first.records.isEmpty)
    }

    @Test("Unsupported schema throws a diagnostic and returns no records")
    func unsupportedSchemaThrowsWithDiagnostic() async throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(schemaVersion: 63)
        do {
            _ = try await extractor(databasePath: path).extract()
            Issue.record("expected unsupported schema error")
        } catch OpenCodeExtractionError.unsupportedSchema(let reason) {
            #expect(reason.contains("schemaVersion=63"))
        }
    }

    @Test("WAL-only schema change throws unsupportedSchema instead of reading under the stale gate")
    func walOnlySchemaChangeThrows() async throws {
        let fixture = try OpenCodeWALFixture()
        try fixture.alterSessionSchemaInWAL()

        do {
            _ = try await extractor(databasePath: fixture.databasePath).extract()
            Issue.record("expected unsupported schema error for WAL-only schema change")
        } catch OpenCodeExtractionError.unsupportedSchema(let reason) {
            #expect(reason.contains("session_v2.model"))
        }
    }

    @Test("Missing installation and unsupported version are explicit errors")
    func unusableInstallationThrows() async throws {
        let missing = extractor(databasePath: "/nonexistent/opencode.db", fileExists: false)
        await #expect(throws: OpenCodeExtractionError.self) { try await missing.extract() }
        let oldVersion = extractor(databasePath: "/tmp/opencode.db", version: "1.0.0")
        await #expect(throws: OpenCodeExtractionError.self) { try await oldVersion.extract() }
    }
}
