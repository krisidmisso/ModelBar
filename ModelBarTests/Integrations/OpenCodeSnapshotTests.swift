import Foundation
import SQLite3
import Testing
@testable import ModelBar

@Suite("OpenCodeSnapshot")
struct OpenCodeSnapshotTests {
    @Test("Snapshot includes uncheckpointed WAL rows without changing source files")
    func snapshotIncludesUncheckpointedWALRows() throws {
        let fixture = try OpenCodeWALFixture()
        let before = try fixture.fileState()
        let shmBefore = try fixture.shmMetadata()

        let snapshot = try OpenCodeSnapshotProvider().makeSnapshot(sourceDatabasePath: fixture.databasePath)
        defer { try? snapshot.cleanup() }

        let rows = try OpenCodeReadOnlyConnection(path: snapshot.databasePath)
            .rows("SELECT id FROM session_v2;")
        #expect(rows.contains { $0["id"] == "wal-session" })

        // The backup API writes schema cookie 1 into a fresh destination
        // regardless of the source, so the provider reports the source
        // cookie read through its WAL-aware connection instead.
        #expect(snapshot.sourceSchemaVersion == 64)
        #expect(try fixture.fileState() == before)
        #expect(try fixture.shmMetadata() == shmBefore)
    }

    @Test("Missing source throws explicit error")
    func missingSourceThrowsExplicitError() {
        #expect(throws: OpenCodeSnapshotError.self) {
            try OpenCodeSnapshotProvider().makeSnapshot(sourceDatabasePath: "/nonexistent/opencode/opencode.db")
        }
    }

    @Test("Missing WAL sidecar throws instead of falling back to a stale read")
    func missingSidecarThrowsExplicitError() throws {
        let fixture = try OpenCodeWALFixture()
        try FileManager.default.removeItem(atPath: fixture.shmPath)
        do {
            _ = try OpenCodeSnapshotProvider().makeSnapshot(sourceDatabasePath: fixture.databasePath)
            Issue.record("Expected missing shared-memory sidecar error")
        } catch let error as OpenCodeSnapshotError {
            #expect(error.localizedDescription.contains("shared-memory sidecar"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
