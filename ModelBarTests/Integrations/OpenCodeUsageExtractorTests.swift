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
        #expect(record.integrationID == "opencode")
        #expect(record.costType == .providerReported)
        #expect(try fixture.fileState() == before)
        #expect(try fixture.shmMetadata() == shmBefore)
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

    @Test("Missing installation and unsupported version are explicit errors")
    func unusableInstallationThrows() async throws {
        let missing = extractor(databasePath: "/nonexistent/opencode.db", fileExists: false)
        await #expect(throws: OpenCodeExtractionError.self) { try await missing.extract() }
        let oldVersion = extractor(databasePath: "/tmp/opencode.db", version: "1.0.0")
        await #expect(throws: OpenCodeExtractionError.self) { try await oldVersion.extract() }
    }
}
