import Foundation

/// Coordinates discovery, schema gating, snapshot creation, session reading,
/// and mapping into one session-level extraction result.
///
/// The schema gate runs against the original database and again against the
/// snapshot (the snapshot verdict is authoritative, since the immutable
/// original read cannot see WAL-only schema changes). Sessions are read from
/// a temporary SQLite-backup snapshot so uncheckpointed WAL content is
/// included without writing to OpenCode's persisted files. The snapshot is
/// deleted before `extract()` returns.
nonisolated struct OpenCodeUsageExtractor: Sendable {
    private let discovery: OpenCodeDiscoveryService
    private let schemaInspector: OpenCodeSchemaInspector
    private let snapshotProvider: OpenCodeSnapshotProvider
    private let now: Date?

    init(
        discovery: OpenCodeDiscoveryService = OpenCodeDiscoveryService(),
        schemaInspector: OpenCodeSchemaInspector = OpenCodeSchemaInspector(),
        snapshotProvider: OpenCodeSnapshotProvider = OpenCodeSnapshotProvider(),
        now: Date? = nil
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

        // Re-gate on the snapshot itself: the original-DB inspection above is
        // an immutable read that cannot see uncheckpointed WAL, so a schema
        // migration living only in the WAL would otherwise be read under the
        // stale schema object. Structure (tables/columns) comes from the
        // snapshot inspection; the version from the provider's WAL-aware
        // source cookie, because the backup API resets the destination
        // cookie to 1 regardless of the source value.
        let snapshotSchema: OpenCodeSchema
        do {
            snapshotSchema = try schemaInspector.inspect(databasePath: snapshot.databasePath)
        } catch {
            throw OpenCodeExtractionError.schemaInspectionFailed(error.localizedDescription)
        }
        let versionSupported = OpenCodeSchemaInspector.supportsSchemaVersion(
            snapshot.sourceSchemaVersion
        )
        let structureSupported = snapshotSchema.support.tablesPresent && snapshotSchema.support.columnsPresent
        guard versionSupported, structureSupported else {
            var missingItems = snapshotSchema.missingItems.filter { !$0.hasPrefix("schemaVersion=") }
            if !versionSupported {
                missingItems.append(
                    "schemaVersion=\(snapshot.sourceSchemaVersion) (minimum supported \(OpenCodeSchemaInspector.minimumSupportedSchemaVersion))"
                )
            }
            throw OpenCodeExtractionError.unsupportedSchema(
                "Unsupported OpenCode schema: " + missingItems.sorted().joined(separator: ", ")
            )
        }
        let effectiveSchema = OpenCodeSchema(
            schemaVersion: snapshot.sourceSchemaVersion,
            tableNames: snapshotSchema.tableNames,
            columnsByTable: snapshotSchema.columnsByTable,
            support: OpenCodeSchemaSupport(
                versionSupported: true,
                tablesPresent: true,
                columnsPresent: true
            ),
            missingItems: []
        )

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
                schema: effectiveSchema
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
        let collectedAt = now ?? Date()
        for session in sessions {
            let outcome = mapper.map(session, now: collectedAt)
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
