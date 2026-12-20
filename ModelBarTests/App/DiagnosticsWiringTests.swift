import Foundation
import Testing
@testable import ModelBar

private func diagnosticsTempDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ModelBarDiagnosticsWiring-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

private func wiringRecord(
    integrationID: String,
    sourceRecordID: String = "record-1",
    sessionID: String = "session-1",
    project: String = "project"
) throws -> UsageRecord {
    try UsageRecord(
        timestamp: Date(timeIntervalSince1970: 1_800_000_000),
        provider: "provider",
        application: integrationID,
        model: "model",
        project: project,
        sessionID: sessionID,
        inputTokens: 100,
        outputTokens: 50,
        costUSD: nil,
        costType: .unknown,
        source: .localFile,
        externalRequestID: "request-1",
        integrationID: integrationID,
        sourceRecordID: sourceRecordID,
        collectedAt: Date(timeIntervalSince1970: 1_800_000_001)
    )
}

private nonisolated struct DiagnosticsWiringError: Error, LocalizedError, Sendable {
    let message: String

    var errorDescription: String? { message }
}

private nonisolated struct DiagnosticsWiringAdapter: UsageSourceAdapter {
    enum DiscoveryBehavior: Sendable {
        case success
        case rawError(String)
        case readFailed
    }

    enum FetchBehavior: Sendable {
        case records([UsageRecord], issueSummaries: [String])
        case rawError(String)
        case sourceUnavailable
    }

    let id: String
    let displayName: String
    let category: IntegrationCategory = .application
    let subcategory: IntegrationSubcategory = .developerTool
    let metadata: IntegrationMetadata
    let status: IntegrationStatus
    let connectionState: IntegrationConnectionState
    let capabilities: UsageCapabilities
    let evidence: [DiscoveryEvidence]
    let discovery: DiscoveryBehavior
    let fetch: FetchBehavior
    let syncParticipation: Bool

    init(
        id: String,
        metadata: IntegrationMetadata = IntegrationMetadata(summary: "Wiring fixture"),
        status: IntegrationStatus = .supported,
        connectionState: IntegrationConnectionState = .connected,
        capabilities: UsageCapabilities = UsageCapabilities(),
        evidence: [DiscoveryEvidence] = [],
        discovery: DiscoveryBehavior = .success,
        fetch: FetchBehavior = .records([], issueSummaries: []),
        participatesInUsageSync: Bool = true
    ) {
        self.id = id
        self.displayName = id.capitalized
        self.metadata = metadata
        self.status = status
        self.connectionState = connectionState
        self.capabilities = capabilities
        self.evidence = evidence
        self.discovery = discovery
        self.fetch = fetch
        self.syncParticipation = participatesInUsageSync
    }

    var participatesInUsageSync: Bool { syncParticipation }
    var defaultConnectionState: IntegrationConnectionState { connectionState }

    var lastSyncIssueSummaries: [String] {
        if case .records(_, let issueSummaries) = fetch {
            return issueSummaries
        }
        return []
    }

    func discover() async throws -> DiscoveryResult {
        switch discovery {
        case .success:
            return DiscoveryResult(
                integrationID: id,
                status: status,
                detectedAt: Date(timeIntervalSince1970: 1_800_000_000),
                evidence: evidence,
                capabilities: capabilities
            )
        case .rawError(let message):
            throw DiagnosticsWiringError(message: message)
        case .readFailed:
            throw ClaudeCodeExtractionError.readFailed("/Users/alice/secret")
        }
    }

    func capabilities() async -> UsageCapabilities { capabilities }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        switch fetch {
        case .records(let records, _):
            return records
        case .rawError(let message):
            throw DiagnosticsWiringError(message: message)
        case .sourceUnavailable:
            throw CodexCLIExtractionError.sourceUnavailable("/Users/alice/secret")
        }
    }
}

@MainActor
@Suite("DiagnosticsWiring")
struct DiagnosticsWiringTests {

    private func makeModel(
        database: Database,
        adapters: [any UsageSourceAdapter],
        diagnosticsLog: DiagnosticsLog
    ) throws -> AppModel {
        AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: adapters),
            credentialStore: InMemoryCredentialStore(),
            diagnosticsLog: diagnosticsLog
        )
    }

    @Test("Refresh records ordered safe lifecycle events")
    func refreshRecordsLifecycleEvents() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let log = DiagnosticsLog(fileURL: root.appendingPathComponent("events.jsonl"))
        let safeSummary = "1 record(s) skipped or flagged during Stub extraction (malformed line)"
        let record = try wiringRecord(integrationID: "stub")
        let capabilities = UsageCapabilities(supportsHistoricalUsage: true)
        let adapter = DiagnosticsWiringAdapter(
            id: "stub",
            capabilities: capabilities,
            evidence: [.usageSource(path: "/Users/alice/secret")],
            fetch: .records([record], issueSummaries: [safeSummary])
        )
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.refresh()

        #expect(model.lastError == nil)
        #expect(model.usageRecords.map(\.sourceRecordID) == ["record-1"])
        let events = try log.events()
        #expect(events.count == 4)
        #expect(events[0].kind == .refreshStarted)
        #expect(
            events[1].kind == .discoveryCompleted(
                integrationID: "stub",
                status: .supported,
                connectionState: .connected,
                capabilities: capabilities,
                evidenceKinds: [.usageSource]
            )
        )
        #expect(
            events[2].kind == .syncCompleted(
                integrationID: "stub",
                inserted: 1,
                updated: 0,
                issueSummaries: [safeSummary],
                connectionState: .connected
            )
        )
        guard case .refreshCompleted(let summary) = events[3].kind else {
            Issue.record("Expected refreshCompleted event")
            return
        }
        #expect(summary.durationMilliseconds >= 0)
        #expect(summary.discoveryFailures == 0)
        #expect(summary.syncFailures == 0)
        #expect(summary.inserted == 1)
        #expect(summary.updated == 0)

        let report = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(report.contains("  stub: status=supported connection=connected"))
        #expect(report.contains("syncCompleted integration=stub inserted=1 updated=0 connection=connected"))
        #expect(report.contains("    issue: \(safeSummary)"))
        #expect(!report.contains("/Users/alice"))
    }

    @Test("Toggling diagnostics off clears events and stops writes")
    func togglingOffClearsLogAndStopsRecording() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let eventsURL = root.appendingPathComponent("events.jsonl")
        let log = DiagnosticsLog(fileURL: eventsURL)
        let adapter = DiagnosticsWiringAdapter(
            id: "stub",
            fetch: .records([try wiringRecord(integrationID: "stub")], issueSummaries: [])
        )
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.refresh()
        #expect(try !log.events().isEmpty)
        #expect(FileManager.default.fileExists(atPath: eventsURL.path))

        await model.setDiagnosticLoggingEnabled(false)

        #expect(model.lastError == nil)
        #expect(!model.settings.diagnosticLogEnabled)
        #expect(try log.events().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: eventsURL.path))
        let persisted = try await SettingsRepository(database: database).load()
        #expect(!persisted.diagnosticLogEnabled)
        let disabledReport = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(disabledReport.contains("Diagnostic logging: disabled"))
        #expect(disabledReport.contains("  (diagnostic logging is off; no recent events included)"))
        #expect(!disabledReport.contains("refreshStarted"))

        await model.refresh()
        #expect(try log.events().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: eventsURL.path))

        await model.setDiagnosticLoggingEnabled(true)
        #expect(model.lastError == nil)
        #expect(model.settings.diagnosticLogEnabled)
        #expect(try log.events().isEmpty)

        await model.refresh()
        #expect(try !log.events().isEmpty)
        #expect(FileManager.default.fileExists(atPath: eventsURL.path))
    }

    @Test("Clear removes stored events")
    func clearRemovesEvents() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let log = DiagnosticsLog(fileURL: root.appendingPathComponent("events.jsonl"))
        let adapter = DiagnosticsWiringAdapter(
            id: "stub",
            fetch: .records([try wiringRecord(integrationID: "stub")], issueSummaries: [])
        )
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.refresh()
        #expect(try !log.events().isEmpty)

        model.clearDiagnosticLog()

        #expect(model.lastError == nil)
        #expect(try log.events().isEmpty)
        let report = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(report.contains("  (no events recorded)"))
    }

    @Test("First diagnostics preview contains current events and clears with log")
    func diagnosticsPreviewReflectsClearedLog() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let eventsURL = root.appendingPathComponent("events.jsonl")
        let log = DiagnosticsLog(fileURL: eventsURL)
        let adapter = DiagnosticsWiringAdapter(
            id: "stub",
            fetch: .records([try wiringRecord(integrationID: "stub")], issueSummaries: [])
        )
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.refresh()
        let generatedAt = Date(timeIntervalSince1970: 1_800_000_010)
        let first = model.makeDiagnosticsPreview(generatedAt: generatedAt)

        #expect(first.report.contains("refreshStarted"))
        #expect(first.report.contains("refreshCompleted"))
        #expect(first.fileName == DiagnosticsReportBuilder.fileName(for: generatedAt))

        model.clearDiagnosticLog()
        let second = model.makeDiagnosticsPreview(generatedAt: generatedAt)

        #expect(first.id != second.id)
        #expect(!second.report.contains("refreshStarted"))
        #expect(!second.report.contains("refreshCompleted"))
        #expect(second.report.contains("  (no events recorded)"))
    }

    @Test("Clearing diagnostics log removes stale events even while logging is disabled")
    func clearRemovesEventsWhileDisabled() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let eventsURL = root.appendingPathComponent("events.jsonl")
        let log = DiagnosticsLog(fileURL: eventsURL)
        let adapter = DiagnosticsWiringAdapter(
            id: "stub",
            fetch: .records([try wiringRecord(integrationID: "stub")], issueSummaries: [])
        )
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.setDiagnosticLoggingEnabled(false)
        try log.append(DiagnosticEvent(kind: .appLaunched))
        #expect(try !log.events().isEmpty)

        model.clearDiagnosticLog()

        #expect(try log.events().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: eventsURL.path))
        let preview = model.makeDiagnosticsPreview(
            generatedAt: Date(timeIntervalSince1970: 1_800_000_010)
        )
        #expect(!preview.report.contains("appLaunched"))
        #expect(preview.report.contains("(diagnostic logging is off; no recent events included)"))
    }

    @Test("Diagnostics report excludes private paths and raw errors")
    func diagnosticsReportExcludesPrivatePathsAndRawErrors() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let log = DiagnosticsLog(fileURL: root.appendingPathComponent("events.jsonl"))
        let privatePath = "/Users/alice/secret/source"
        let record = try wiringRecord(
            integrationID: "safe-success",
            sourceRecordID: "session-secret-req-1",
            sessionID: "session-secret",
            project: "/Users/alice/secret/project"
        )
        let successAdapter = DiagnosticsWiringAdapter(
            id: "safe-success",
            metadata: IntegrationMetadata(
                summary: "secret summary \(privatePath)",
                sourceLocation: privatePath
            ),
            evidence: [.usageSource(path: privatePath)],
            fetch: .records([record], issueSummaries: [])
        )
        let failingAdapter = DiagnosticsWiringAdapter(
            id: "failing-sync",
            metadata: IntegrationMetadata(summary: "failing fixture", sourceLocation: privatePath),
            evidence: [.usageSource(path: privatePath)],
            fetch: .rawError("failed to open \(privatePath)/session-secret-req-1")
        )
        let model = try makeModel(
            database: database,
            adapters: [successAdapter, failingAdapter],
            diagnosticsLog: log
        )

        await model.refresh()

        #expect(model.lastError?.contains("/Users/alice/secret") == true)
        #expect(model.usageRecords.contains { $0.sourceRecordID == "session-secret-req-1" })
        #expect(
            model.integrations.first { $0.id == "safe-success" }?.metadata.sourceLocation
                == privatePath
        )
        let report = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(report.contains("safe-success: status=supported connection=connected"))
        #expect(report.contains("failing-sync: status=supported connection=connected"))
        #expect(report.contains("syncFailed integration=failing-sync category=unknown"))
        #expect(report.contains("evidence=usageSource"))
        #expect(!report.contains("/Users/alice"))
        #expect(!report.contains("secret"))
        #expect(!report.contains("session-secret-req-1"))
        #expect(!report.contains("req-secret-1"))
        #expect(!report.contains("failed to open"))
        #expect(!report.contains("open "))
    }

    @Test("Diagnostic write failure does not fail refresh")
    func diagnosticWriteFailureDoesNotFailRefresh() async throws {
        let root = try diagnosticsTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let blocker = root.appendingPathComponent("blocker")
        try Data("not a directory".utf8).write(to: blocker)
        let log = DiagnosticsLog(fileURL: blocker.appendingPathComponent("events.jsonl"))
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let adapter = DiagnosticsWiringAdapter(
            id: "stub",
            fetch: .records([try wiringRecord(integrationID: "stub")], issueSummaries: [])
        )
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.refresh()

        #expect(model.usageRecords.count == 1)
        #expect(model.lastError == nil)
        #expect(try log.events().isEmpty)
        let report = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(report.contains("  stub: status=supported connection=connected"))
        #expect(report.contains("  (no events recorded)"))
    }

    @Test("Clear failure after disabling logging reports the clear error")
    func clearFailureAfterDisablingReportsClearError() async throws {
        let root = try diagnosticsTempDirectory()
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: root.path
            )
            try? FileManager.default.removeItem(at: root)
        }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let eventsURL = root.appendingPathComponent("events.jsonl")
        let log = DiagnosticsLog(fileURL: eventsURL)
        try log.append(DiagnosticEvent(kind: .refreshStarted))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: root.path)
        let adapter = DiagnosticsWiringAdapter(id: "stub")
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.setDiagnosticLoggingEnabled(false)

        #expect(!model.settings.diagnosticLogEnabled)
        let persisted = try await SettingsRepository(database: database).load()
        #expect(!persisted.diagnosticLogEnabled)
        #expect(model.lastError == "Could not clear diagnostic log.")
        #expect(FileManager.default.fileExists(atPath: eventsURL.path))
    }

    @Test("Navigation changes are recorded only while logging is enabled")
    func navigationEventsRespectLoggingSetting() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let log = DiagnosticsLog.inMemory()
        let adapter = DiagnosticsWiringAdapter(id: "stub")
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        model.recordNavigation(section: .integrations)
        #expect(try log.events().isEmpty)

        try await model.settingsStore.load()
        let appState = AppState()
        appState.onSectionChange = { [weak model] section in
            model?.recordNavigation(section: section)
        }
        appState.select(section: .integrations)
        appState.requestDashboard(section: .history)
        let recorded = try log.events()
        #expect(
            recorded.map(\.kind)
                == [
                    .navigationChanged(section: .integrations),
                    .navigationChanged(section: .history),
                ]
        )
        #expect(!recorded.contains { event in
            guard case .navigationChanged(let section) = event.kind else { return false }
            return section.rawValue.contains("/")
        })

        let report = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(report.contains("navigationChanged section=integrations"))
        #expect(report.contains("navigationChanged section=history"))
        #expect(!report.contains("/Users/alice"))

        await model.setDiagnosticLoggingEnabled(false)
        model.recordNavigation(section: .settings)
        #expect(try log.events().isEmpty)
    }

    @Test("Started model records app launch event")
    func startRecordsAppLaunch() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let log = DiagnosticsLog.inMemory()
        let adapter = DiagnosticsWiringAdapter(id: "stub")
        let model = try makeModel(database: database, adapters: [adapter], diagnosticsLog: log)

        await model.start()

        let events = try log.events()
        #expect(events.first?.kind == .appLaunched)
        #expect(events.contains { $0.kind == .refreshStarted })
    }

    @Test("Refresh records typed discovery and sync failure categories")
    func recordsTypedFailureCategories() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let log = DiagnosticsLog.inMemory()
        let discoveryFailure = DiagnosticsWiringAdapter(
            id: "typed-discovery",
            discovery: .readFailed,
            participatesInUsageSync: false
        )
        let syncFailure = DiagnosticsWiringAdapter(
            id: "typed-sync",
            fetch: .sourceUnavailable
        )
        let model = try makeModel(
            database: database,
            adapters: [discoveryFailure, syncFailure],
            diagnosticsLog: log
        )

        await model.refresh()

        let events = try log.events()
        #expect(
            events.contains {
                $0.kind == .discoveryFailed(integrationID: "typed-discovery", category: .readFailed)
            }
        )
        #expect(
            events.contains {
                $0.kind == .syncFailed(integrationID: "typed-sync", category: .sourceUnavailable)
            }
        )
        guard case .refreshCompleted(let summary) = events.last?.kind else {
            Issue.record("Expected refreshCompleted event")
            return
        }
        #expect(summary.discoveryFailures == 1)
        #expect(summary.syncFailures == 1)
        let report = model.diagnosticsReport(generatedAt: Date(timeIntervalSince1970: 1_800_000_010))
        #expect(report.contains("discoveryFailed integration=typed-discovery category=readFailed"))
        #expect(report.contains("syncFailed integration=typed-sync category=sourceUnavailable"))
        #expect(!report.contains("/Users/alice"))
    }
}
