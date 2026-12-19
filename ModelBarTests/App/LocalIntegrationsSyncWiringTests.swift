import Foundation
import Testing
@testable import ModelBar

@MainActor
@Suite("LocalIntegrationsSyncWiring")
struct LocalIntegrationsSyncWiringTests {

    @MainActor
    private struct Fixture {
        let root: URL
        let home: URL
        let emptyApplications: URL
        let isolatedBin: URL
        let claudeFile: URL
        let codexFile: URL

        init() throws {
            let manager = FileManager.default
            root = manager.temporaryDirectory
                .appendingPathComponent("LocalIntegrationsSyncWiring-\(UUID().uuidString)", isDirectory: true)
            home = root.appendingPathComponent("home", isDirectory: true)
            emptyApplications = root.appendingPathComponent("Applications", isDirectory: true)
            isolatedBin = root.appendingPathComponent("bin", isDirectory: true)
            try manager.createDirectory(at: home, withIntermediateDirectories: true)
            try manager.createDirectory(at: emptyApplications, withIntermediateDirectories: true)
            try manager.createDirectory(at: isolatedBin, withIntermediateDirectories: true)

            let claudeDirectory = home
                .appendingPathComponent(".claude/projects/Project With Space", isDirectory: true)
            try manager.createDirectory(at: claudeDirectory, withIntermediateDirectories: true)
            let claudeURL = claudeDirectory.appendingPathComponent("session-1.jsonl")
            try Self.writeLines(Self.claudeLines(includeNewMessage: false), to: claudeURL)
            claudeFile = claudeURL

            let codexDirectory = home
                .appendingPathComponent(".codex/sessions/2026/12/18", isDirectory: true)
            try manager.createDirectory(at: codexDirectory, withIntermediateDirectories: true)
            let codexURL = codexDirectory.appendingPathComponent("rollout-test.jsonl")
            try Self.writeLines(Self.codexLines(includeThirdDelta: false), to: codexURL)
            codexFile = codexURL
        }

        var environment: [String: String] {
            ["PATH": isolatedBin.path]
        }

        var claudeRoot: URL {
            home.appendingPathComponent(".claude/projects", isDirectory: true)
        }

        var codexRoot: URL {
            home.appendingPathComponent(".codex/sessions", isDirectory: true)
        }

        static func claudeLines(includeNewMessage: Bool) -> [String] {
            var lines: [String] = [
                ClaudeCodeFixtureLines.assistant(
                    sessionId: "s1",
                    uuid: "uuid-1",
                    timestamp: "2026-12-18T10:00:00.000Z",
                    cwd: "/work/ModelBar",
                    requestId: "req-1",
                    messageId: "msg-1",
                    model: "claude-sonnet-4-5",
                    usage: ClaudeCodeFixtureLines.usage(input: 100, output: 50, cacheCreation: 20, cacheRead: 30)
                ),
                ClaudeCodeFixtureLines.assistant(
                    sessionId: "s1",
                    uuid: "uuid-2",
                    timestamp: "2026-12-18T10:01:00.000Z",
                    cwd: "/work/ModelBar",
                    requestId: "req-2",
                    messageId: "msg-2",
                    model: "claude-sonnet-4-5",
                    usage: ClaudeCodeFixtureLines.usage(input: 200, output: 80, cacheCreation: 10, cacheRead: 40)
                ),
            ]
            if includeNewMessage {
                lines.append(
                    ClaudeCodeFixtureLines.assistant(
                        sessionId: "s1",
                        uuid: "uuid-3",
                        timestamp: "2026-12-18T10:02:00.000Z",
                        cwd: "/work/ModelBar",
                        requestId: "req-3",
                        messageId: "msg-3",
                        model: "claude-sonnet-4-5",
                        usage: ClaudeCodeFixtureLines.usage(input: 300, output: 100, cacheCreation: 5, cacheRead: 10)
                    )
                )
            }
            return lines
        }

        static func codexLines(includeThirdDelta: Bool) -> [String] {
            var lines: [String] = [
                CodexCLIFixtureLines.sessionMeta(id: "codex-session", cwd: "/work/Codex"),
                CodexCLIFixtureLines.turnContext(model: "gpt-5-codex"),
                CodexCLIFixtureLines.tokenCount(
                    timestamp: CodexCLITestClock.t1,
                    total: CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
                ),
                CodexCLIFixtureLines.tokenCount(
                    timestamp: CodexCLITestClock.t2,
                    total: CodexCLIFixtureLines.usage(input: 160, cached: 60, output: 50, reasoning: 20)
                ),
            ]
            if includeThirdDelta {
                lines.append(
                    CodexCLIFixtureLines.tokenCount(
                        timestamp: CodexCLITestClock.t3,
                        total: CodexCLIFixtureLines.usage(input: 230, cached: 90, output: 70, reasoning: 30)
                    )
                )
            }
            return lines
        }

        static func writeLines(_ lines: [String], to url: URL) throws {
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url)
        }

        func writeLines(_ lines: [String], to url: URL) throws {
            try Self.writeLines(lines, to: url)
        }

        func writeUpdatedClaudeFile() throws {
            var lines = Self.claudeLines(includeNewMessage: true)
            lines[0] = ClaudeCodeFixtureLines.assistant(
                sessionId: "s1",
                uuid: "uuid-1",
                timestamp: "2026-12-18T10:00:00.000Z",
                cwd: "/work/ModelBar",
                requestId: "req-1",
                messageId: "msg-1",
                model: "claude-sonnet-4-5",
                usage: ClaudeCodeFixtureLines.usage(input: 150, output: 75, cacheCreation: 25, cacheRead: 35)
            )
            try writeLines(lines, to: claudeFile)
        }

        func writeUpdatedCodexFile() throws {
            try writeLines(Self.codexLines(includeThirdDelta: true), to: codexFile)
        }

        func makeModel(database: Database) throws -> AppModel {
            let env = environment
            let claudeDiscovery = ClaudeCodeDiscoveryService(homeDirectory: home, environment: env)
            let claudeAdapter = ClaudeCodeAdapter(
                discovery: claudeDiscovery,
                extractor: ClaudeCodeUsageExtractor(discovery: claudeDiscovery)
            )
            let codexDiscovery = CodexCLIDiscoveryService(homeDirectory: home, environment: env)
            let codexAdapter = CodexCLIAdapter(
                discovery: codexDiscovery,
                extractor: CodexCLIUsageExtractor(discovery: codexDiscovery)
            )
            let cursorAdapter = CursorAdapter(
                discovery: CursorDiscoveryService(
                    homeDirectory: home,
                    applicationDirectories: [emptyApplications],
                    environment: env
                )
            )
            return AppModel(
                database: database,
                registry: try IntegrationRegistry(adapters: [claudeAdapter, codexAdapter, cursorAdapter]),
                credentialStore: InMemoryCredentialStore()
            )
        }

        func appendMalformedLineToClaudeFile() throws {
            var lines = Self.claudeLines(includeNewMessage: false)
            lines.append("{this is not valid json")
            try writeLines(lines, to: claudeFile)
        }

        func snapshot(of url: URL) throws -> (Data, Date?) {
            let data = try Data(contentsOf: url)
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            return (data, attributes[.modificationDate] as? Date)
        }

        func destroy() {
            try? FileManager.default.removeItem(at: root)
        }
    }

    @Test("Refresh persists real local adapters and updates in place")
    func refreshPersistsRealLocalAdaptersAndUpdatesInPlace() async throws {
        let fixture = try Fixture()
        defer { fixture.destroy() }
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = try fixture.makeModel(database: database)

        let initialClaude = try fixture.snapshot(of: fixture.claudeFile)
        let initialCodex = try fixture.snapshot(of: fixture.codexFile)

        await model.refresh()

        #expect(model.integrations.map(\.id) == ["claude-code", "codex-cli", "cursor"])
        let claude = try #require(model.integrations.first { $0.id == "claude-code" })
        #expect(claude.status == .supported)
        #expect(claude.connectionState == .connected)
        #expect(claude.metadata.sourceLocation == fixture.claudeRoot.path)
        #expect(claude.metadata.lastSuccessfulSyncAt != nil)

        let codex = try #require(model.integrations.first { $0.id == "codex-cli" })
        #expect(codex.status == .supported)
        #expect(codex.connectionState == .connected)
        #expect(codex.metadata.sourceLocation == fixture.codexRoot.path)
        #expect(codex.metadata.lastSuccessfulSyncAt != nil)

        let cursor = try #require(model.integrations.first { $0.id == "cursor" })
        #expect(cursor.status == .notDetected)
        #expect(cursor.connectionState == .notConnected)
        #expect(model.lastError == nil)

        #expect(model.usageRecords.count == 4)
        #expect(model.usageRecords.allSatisfy { $0.costType == .unknown && $0.costUSD == nil })
        #expect(Set(model.usageRecords.map(\.integrationID)) == ["claude-code", "codex-cli"])
        #expect(Set(model.usageRecords.filter { $0.integrationID == "claude-code" }.map(\.sourceRecordID))
            == ["s1|req-1", "s1|req-2"])
        #expect(Set(model.usageRecords.filter { $0.integrationID == "codex-cli" }.map(\.sourceRecordID))
            == ["codex-session|total:100:40:30:10", "codex-session|total:160:60:50:20"])
        #expect(model.usageRecords.filter { $0.integrationID == "claude-code" }
            .allSatisfy { $0.application == "claude-code" })
        #expect(model.usageRecords.filter { $0.integrationID == "codex-cli" }
            .allSatisfy { $0.application == "codex-cli" })

        #expect(try fixture.snapshot(of: fixture.claudeFile).0 == initialClaude.0)
        #expect(try fixture.snapshot(of: fixture.claudeFile).1 == initialClaude.1)
        #expect(try fixture.snapshot(of: fixture.codexFile).0 == initialCodex.0)
        #expect(try fixture.snapshot(of: fixture.codexFile).1 == initialCodex.1)

        await model.refresh()
        #expect(model.usageRecords.count == 4)
        #expect(try await UsageRepository(database: database).recordCount() == 4)
        #expect(try fixture.snapshot(of: fixture.claudeFile).0 == initialClaude.0)
        #expect(try fixture.snapshot(of: fixture.claudeFile).1 == initialClaude.1)
        #expect(try fixture.snapshot(of: fixture.codexFile).0 == initialCodex.0)
        #expect(try fixture.snapshot(of: fixture.codexFile).1 == initialCodex.1)

        try fixture.writeUpdatedClaudeFile()
        try fixture.writeUpdatedCodexFile()
        let updatedClaude = try fixture.snapshot(of: fixture.claudeFile)
        let updatedCodex = try fixture.snapshot(of: fixture.codexFile)

        await model.refresh()

        #expect(model.usageRecords.count == 6)
        let claudeRecords = model.usageRecords.filter { $0.integrationID == "claude-code" }
        #expect(claudeRecords.count == 3)
        let updatedRecord = try #require(claudeRecords.filter { $0.sourceRecordID == "s1|req-1" }.first)
        #expect(claudeRecords.filter { $0.sourceRecordID == "s1|req-1" }.count == 1)
        #expect(updatedRecord.inputTokens == 150)
        #expect(updatedRecord.outputTokens == 75)
        #expect(updatedRecord.cachedInputTokens == 35)
        #expect(updatedRecord.cacheCreationTokens == 25)

        let codexRecords = model.usageRecords.filter { $0.integrationID == "codex-cli" }
        #expect(codexRecords.count == 3)
        let newDelta = try #require(codexRecords.first { $0.sourceRecordID == "codex-session|total:230:90:70:30" })
        #expect(newDelta.inputTokens == 70)
        #expect(newDelta.cachedInputTokens == 30)
        #expect(newDelta.outputTokens == 20)
        #expect(newDelta.reasoningTokens == 10)

        #expect(try fixture.snapshot(of: fixture.claudeFile).0 == updatedClaude.0)
        #expect(try fixture.snapshot(of: fixture.claudeFile).1 == updatedClaude.1)
        #expect(try fixture.snapshot(of: fixture.codexFile).0 == updatedCodex.0)
        #expect(try fixture.snapshot(of: fixture.codexFile).1 == updatedCodex.1)
        #expect(try await UsageRepository(database: database).recordCount() == 6)
    }

    @Test("Permission denied integrations remain needsPermission without sync errors")
    func permissionDeniedIntegrationsRemainNeedsPermissionWithoutSyncError() async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory
            .appendingPathComponent("LocalIntegrationsSyncWiring-perm-\(UUID().uuidString)", isDirectory: true)
        let home = root.appendingPathComponent("home", isDirectory: true)
        let emptyApplications = root.appendingPathComponent("Applications", isDirectory: true)
        let isolatedBin = root.appendingPathComponent("bin", isDirectory: true)
        defer { try? manager.removeItem(at: root) }

        try manager.createDirectory(at: home.appendingPathComponent(".claude", isDirectory: true), withIntermediateDirectories: true)
        try manager.createDirectory(at: home.appendingPathComponent(".codex", isDirectory: true), withIntermediateDirectories: true)
        try manager.createDirectory(at: emptyApplications, withIntermediateDirectories: true)
        try manager.createDirectory(at: isolatedBin, withIntermediateDirectories: true)
        try Data("not a directory".utf8).write(to: home.appendingPathComponent(".claude/projects"))
        try Data("not a directory".utf8).write(to: home.appendingPathComponent(".codex/sessions"))

        let env = ["PATH": isolatedBin.path]
        let claudeDiscovery = ClaudeCodeDiscoveryService(homeDirectory: home, environment: env)
        let claudeAdapter = ClaudeCodeAdapter(
            discovery: claudeDiscovery,
            extractor: ClaudeCodeUsageExtractor(discovery: claudeDiscovery)
        )
        let codexDiscovery = CodexCLIDiscoveryService(homeDirectory: home, environment: env)
        let codexAdapter = CodexCLIAdapter(
            discovery: codexDiscovery,
            extractor: CodexCLIUsageExtractor(discovery: codexDiscovery)
        )
        let cursorAdapter = CursorAdapter(
            discovery: CursorDiscoveryService(
                homeDirectory: home,
                applicationDirectories: [emptyApplications],
                environment: env
            )
        )

        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [claudeAdapter, codexAdapter, cursorAdapter]),
            credentialStore: InMemoryCredentialStore()
        )

        await model.refresh()

        #expect(model.lastError == nil)
        let claude = try #require(model.integrations.first { $0.id == "claude-code" })
        #expect(claude.status == .needsPermission)
        #expect(claude.connectionState == .notConnected)
        #expect(claude.lastErrorMessage == nil)
        #expect(claude.metadata.lastSuccessfulSyncAt == nil)
        #expect(claude.metadata.limitations.contains("Claude Code data directory is not readable."))

        let codex = try #require(model.integrations.first { $0.id == "codex-cli" })
        #expect(codex.status == .needsPermission)
        #expect(codex.connectionState == .notConnected)
        #expect(codex.lastErrorMessage == nil)
        #expect(codex.metadata.lastSuccessfulSyncAt == nil)
        #expect(codex.metadata.limitations.contains("Codex CLI session directory is not readable."))

        #expect(model.usageRecords.isEmpty)
        #expect(try await UsageRepository(database: database).recordCount() == 0)
    }

    @Test("Malformed line surfaces issue summary without failing other adapters")
    func malformedLineSurfacesIssueSummaryWithoutFailingOtherAdapters() async throws {
        let fixture = try Fixture()
        defer { fixture.destroy() }
        try fixture.appendMalformedLineToClaudeFile()
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = try fixture.makeModel(database: database)

        await model.refresh()

        let claude = try #require(model.integrations.first { $0.id == "claude-code" })
        let summary = "1 record(s) skipped or flagged during Claude Code extraction (malformed line)"
        #expect(claude.metadata.limitations.contains(summary))
        let claudeRecords = model.usageRecords.filter { $0.integrationID == "claude-code" }
        #expect(claudeRecords.count == 2)

        let codexRecords = model.usageRecords.filter { $0.integrationID == "codex-cli" }
        #expect(codexRecords.count == 2)
        #expect(model.lastError == nil)
    }
}
