import Foundation
import Testing
@testable import ModelBar

@Suite("DiagnosticModels")
struct DiagnosticModelsTests {

    @Test("Classifies typed local integration errors without exposing messages")
    func classifiesTypedErrors() {
        #expect(DiagnosticErrorClassifier.category(for: ClaudeCodeExtractionError.readFailed("/tmp/secret")) == .readFailed)
        #expect(DiagnosticErrorClassifier.category(for: ClaudeCodeExtractionError.sourceUnavailable("x")) == .sourceUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: CodexCLIExtractionError.readFailed("x")) == .readFailed)
        #expect(DiagnosticErrorClassifier.category(for: CodexCLIExtractionError.sourceUnavailable("x")) == .sourceUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: CursorAdapterError.usageUnavailable) == .usageUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeExtractionError.installationUnavailable("x")) == .installationUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeExtractionError.schemaInspectionFailed("x")) == .schemaInspectionFailed)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeExtractionError.unsupportedSchema("x")) == .unsupportedSchema)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeExtractionError.snapshotFailed("x")) == .snapshotFailed)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeExtractionError.readFailed("x")) == .readFailed)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSessionReaderError.databaseUnavailable) == .databaseUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSessionReaderError.unsupportedSchema("x")) == .unsupportedSchema)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSessionReaderError.queryFailed("x")) == .queryFailed)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSnapshotError.sourceUnavailable("x")) == .sourceUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSnapshotError.backupFailed("x")) == .backupFailed)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSQLiteError.openFailed("x")) == .databaseUnavailable)
        #expect(DiagnosticErrorClassifier.category(for: OpenCodeSQLiteError.queryFailed("x")) == .queryFailed)
        #expect(DiagnosticErrorClassifier.category(for: DiscoveryFakeError(message: "boom")) == .unknown)
    }

    @Test("Maps evidence to path-free kinds in declared order")
    func mapsEvidenceKinds() {
        let evidence: [DiscoveryEvidence] = [
            .usageSource(path: "/Users/alice/secret"),
            .applicationBundle(path: "/Applications/Cursor.app"),
            .credentialAvailable(kind: "apiKey"),
            .configurationDirectory(path: "/Users/alice/.claude"),
            .mock,
        ]
        #expect(DiagnosticEvidenceSummary.kinds(from: evidence) == [
            .usageSource, .applicationBundle, .credentialAvailable, .configurationDirectory, .mock,
        ])
    }

    @Test("Diagnostic events round-trip through Codable")
    func eventRoundTrip() throws {
        let timestamp = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [
            DiagnosticEvent(timestamp: timestamp, kind: .appLaunched),
            DiagnosticEvent(timestamp: timestamp, kind: .refreshStarted),
            DiagnosticEvent(
                timestamp: timestamp,
                kind: .refreshCompleted(
                    DiagnosticRefreshSummary(
                        durationMilliseconds: 42,
                        discoveryFailures: 1,
                        syncFailures: 2,
                        inserted: 3,
                        updated: 4
                    )
                )
            ),
            DiagnosticEvent(timestamp: timestamp, kind: .refreshFailed(category: .unknown)),
            DiagnosticEvent(
                timestamp: timestamp,
                kind: .discoveryCompleted(
                    integrationID: "claude-code",
                    status: .supported,
                    connectionState: .connected,
                    capabilities: UsageCapabilities(supportsHistoricalUsage: true),
                    evidenceKinds: [.usageSource]
                )
            ),
            DiagnosticEvent(
                timestamp: timestamp,
                kind: .discoveryFailed(integrationID: "codex-cli", category: .sourceUnavailable)
            ),
            DiagnosticEvent(
                timestamp: timestamp,
                kind: .syncCompleted(
                    integrationID: "claude-code",
                    inserted: 1,
                    updated: 2,
                    issueSummaries: ["1 record(s) skipped or flagged during Claude Code extraction (malformed line)"],
                    connectionState: .connected
                )
            ),
            DiagnosticEvent(
                timestamp: timestamp,
                kind: .syncFailed(integrationID: "claude-code", category: .readFailed)
            ),
            DiagnosticEvent(
                timestamp: timestamp,
                kind: .navigationChanged(section: .settings)
            ),
        ]
        let data = try JSONEncoder().encode(events)
        let decoded = try JSONDecoder().decode([DiagnosticEvent].self, from: data)
        #expect(decoded == events)
        #expect(decoded.allSatisfy { $0.schemaVersion == DiagnosticEvent.currentSchemaVersion })
    }
}
