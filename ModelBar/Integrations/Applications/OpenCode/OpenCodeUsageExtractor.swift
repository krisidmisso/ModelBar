import Foundation

/// Coordinates discovery, schema gating, snapshot creation, session reading,
/// and mapping into one session-level extraction result.
///
/// The schema gate runs against the original database. Sessions are read
/// from a temporary SQLite-backup snapshot so uncheckpointed WAL content is
/// included without writing to OpenCode's persisted files. The snapshot is
/// deleted before `extract()` returns.
nonisolated struct OpenCodeUsageExtractor: Sendable {
    private let discovery: OpenCodeDiscoveryService
    private let schemaInspector: OpenCodeSchemaInspector
    private let snapshotProvider: OpenCodeSnapshotProvider
    private let now: Date

    init(
        discovery: OpenCodeDiscoveryService = OpenCodeDiscoveryService(),
        schemaInspector: OpenCodeSchemaInspector = OpenCodeSchemaInspector(),
        snapshotProvider: OpenCodeSnapshotProvider = OpenCodeSnapshotProvider(),
        now: Date = Date()
    ) {
        self.discovery = discovery
        self.schemaInspector = schemaInspector
        self.snapshotProvider = snapshotProvider
        self.now = now
    }

    func extract() async throws -> OpenCodeExtractedUsage {
        let installation = await discovery.discover()
        guard installation.state != .notInstalled,
              installation.state != .unsupportedVersion,
              let databasePath = installation.databasePath else {
            throw OpenCodeExtractionError.installationUnavailable(
                "OpenCode installation is unavailable for extraction (state: \(installation.state.rawValue), version: \(installation.version ?? "unknown"))."
            )
        }

        let schema: OpenCodeSchema
        do {
            schema = try schemaInspector.inspect(databasePath: databasePath)
        } catch {
            throw OpenCodeExtractionError.schemaInspectionFailed(error.localizedDescription)
        }
        guard schema.isSupported else {
            throw OpenCodeExtractionError.unsupportedSchema(
                schema.unsupportedReason
                    ?? "Unsupported OpenCode schema (schemaVersion=\(schema.schemaVersion))."
            )
        }

        let snapshot: OpenCodeSnapshot
        do {
            snapshot = try snapshotProvider.makeSnapshot(sourceDatabasePath: databasePath)
        } catch {
            throw OpenCodeExtractionError.snapshotFailed(error.localizedDescription)
        }
        defer { try? snapshot.cleanup() }

        let snapshotInstallation = OpenCodeInstallation(
            state: .operational,
            version: installation.version,
            dataDirectory: installation.dataDirectory,
            databasePath: snapshot.databasePath,
            limitations: []
        )

        let sessions: [OpenCodeSessionMetadata]
        do {
            sessions = try OpenCodeSessionReader(
                installation: snapshotInstallation,
                schema: schema
            ).readSessions()
        } catch OpenCodeSessionReaderError.unsupportedSchema(let reason) {
            // Keep the schema diagnostic explicit rather than masking it as a
            // generic read failure (e.g. schema changed after inspection).
            throw OpenCodeExtractionError.unsupportedSchema(reason)
        } catch {
            throw OpenCodeExtractionError.readFailed(error.localizedDescription)
        }

        var records: [UsageRecord] = []
        var issues: [OpenCodeExtractionIssue] = []
        let mapper = OpenCodeMapper()
        for session in sessions {
            let outcome = mapper.map(session, now: now)
            if let record = outcome.record {
                records.append(record)
            }
            if let issue = outcome.issue {
                issues.append(issue)
            }
        }

        return OpenCodeExtractedUsage(records: records, issues: issues, granularity: .session)
    }
}
