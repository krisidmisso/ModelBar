import Foundation
import Testing
@testable import ModelBar

private nonisolated struct SyncStubError: Error, LocalizedError, Sendable {
    let message: String

    var errorDescription: String? { message }
}

/// Lock-protected fetch state shared by the sync stubs below. Summaries and
/// connection state only become visible after a fetch, mirroring the real
/// adapter, so tests prove the service reads them after fetching.
private nonisolated final class SyncStubState: @unchecked Sendable {
    private let lock = NSLock()
    private var records: [UsageRecord]
    private let error: SyncStubError?
    private let summariesAfterFetch: [String]
    private let connectionStateAfterFetch: IntegrationConnectionState
    private var fetchCountStorage = 0
    private var summariesStorage: [String] = []
    private var connectionStateStorage: IntegrationConnectionState = .notConnected

    init(
        records: [UsageRecord] = [],
        error: SyncStubError? = nil,
        summariesAfterFetch: [String] = [],
        connectionStateAfterFetch: IntegrationConnectionState = .connected
    ) {
        self.records = records
        self.error = error
        self.summariesAfterFetch = summariesAfterFetch
        self.connectionStateAfterFetch = connectionStateAfterFetch
    }

    var fetchCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return fetchCountStorage
    }

    var summaries: [String] {
        lock.lock()
        defer { lock.unlock() }
        return summariesStorage
    }

    var connectionState: IntegrationConnectionState {
        lock.lock()
        defer { lock.unlock() }
        return connectionStateStorage
    }

    func setRecords(_ records: [UsageRecord]) {
        lock.lock()
        defer { lock.unlock() }
        self.records = records
    }

    func fetch() throws -> [UsageRecord] {
        lock.lock()
        defer { lock.unlock() }
        fetchCountStorage += 1
        if let error {
            summariesStorage = []
            connectionStateStorage = .error
            throw error
        }
        summariesStorage = summariesAfterFetch
        connectionStateStorage = connectionStateAfterFetch
        return records
    }
}

private nonisolated final class StubSyncAdapter: UsageSourceAdapter, @unchecked Sendable {
    let id: String
    let displayName: String
    let category: IntegrationCategory = .application
    let subcategory: IntegrationSubcategory = .developerTool
    let metadata: IntegrationMetadata
    let state: SyncStubState

    init(id: String, state: SyncStubState) {
        self.id = id
        self.displayName = id
        self.state = state
        self.metadata = IntegrationMetadata(summary: "Sync stub")
    }

    var participatesInUsageSync: Bool { true }

    var lastSyncIssueSummaries: [String] { state.summaries }

    var defaultConnectionState: IntegrationConnectionState { state.connectionState }

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(integrationID: id, status: .supported)
    }

    func capabilities() async -> UsageCapabilities {
        UsageCapabilities()
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        try state.fetch()
    }
}

/// Deliberately omits `participatesInUsageSync`, relying on the protocol
/// extension default (`false`) so the sync gate is what's under test.
private nonisolated final class NonParticipatingSyncStubAdapter: UsageSourceAdapter, @unchecked Sendable {
    let id: String
    let displayName: String
    let category: IntegrationCategory = .application
    let subcategory: IntegrationSubcategory = .developerTool
    let metadata: IntegrationMetadata
    let state: SyncStubState

    init(id: String, state: SyncStubState) {
        self.id = id
        self.displayName = id
        self.state = state
        self.metadata = IntegrationMetadata(summary: "Non-participating sync stub")
    }

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(integrationID: id, status: .supported)
    }

    func capabilities() async -> UsageCapabilities {
        UsageCapabilities()
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        try state.fetch()
    }
}

private func recordWithInputTokens(_ record: UsageRecord, inputTokens: Int64) throws -> UsageRecord {
    try UsageRecord(
        id: UUID(),
        timestamp: record.timestamp,
        provider: record.provider,
        application: record.application,
        agent: record.agent,
        model: record.model,
        project: record.project,
        sessionID: record.sessionID,
        inputTokens: inputTokens,
        outputTokens: record.outputTokens,
        cachedInputTokens: record.cachedInputTokens,
        cacheCreationTokens: record.cacheCreationTokens,
        reasoningTokens: record.reasoningTokens,
        costUSD: record.costUSD,
        costType: record.costType,
        source: record.source,
        externalRequestID: record.externalRequestID,
        integrationID: record.integrationID,
        sourceRecordID: record.sourceRecordID,
        collectedAt: record.collectedAt,
        reconciliationStatus: record.reconciliationStatus,
        reconciledWithID: record.reconciledWithID,
        currencyCode: record.currencyCode,
        pricingRuleID: record.pricingRuleID,
        pricingEffectiveDate: record.pricingEffectiveDate
    )
}

@Suite("UsageSyncService")
struct UsageSyncServiceTests {

    private func withRepository(_ body: (UsageRepository) async throws -> Void) async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        try await body(UsageRepository(database: database))
    }

    @Test("Sync persists participating adapters and skips the rest")
    func syncsOnlyParticipatingAdapters() async throws {
        try await withRepository { repository in
            let summaries = ["1 session(s) skipped or flagged during OpenCode extraction (invalid cost)"]
            let realState = SyncStubState(
                records: [makeRecord(integrationID: "stub-real", sourceRecordID: "r1")],
                summariesAfterFetch: summaries,
                connectionStateAfterFetch: .connected
            )
            let realStub = StubSyncAdapter(id: "stub-real", state: realState)
            let nonParticipatingState = SyncStubState(
                records: [makeRecord(integrationID: "stub-mock", sourceRecordID: "r2")]
            )
            let nonParticipatingStub = NonParticipatingSyncStubAdapter(
                id: "stub-mock",
                state: nonParticipatingState
            )
            let service = UsageSyncService(
                registry: try IntegrationRegistry(adapters: [realStub, nonParticipatingStub]),
                repository: repository
            )

            let result = await service.sync()

            let records = try await repository.allRecords()
            #expect(records.map(\.sourceRecordID) == ["r1"])
            #expect(try await repository.recordCount() == 1)
            #expect(realState.fetchCount == 1)
            #expect(nonParticipatingState.fetchCount == 0)
            #expect(result.failures.isEmpty)
            #expect(result.outcomes == [
                UsageSyncOutcome(
                    integrationID: "stub-real",
                    inserted: 1,
                    updated: 0,
                    issueSummaries: summaries,
                    connectionState: .connected
                ),
            ])
        }
    }

    @Test("One failing adapter does not block others")
    func failureIsolation() async throws {
        try await withRepository { repository in
            let throwingStub = StubSyncAdapter(
                id: "stub-throwing",
                state: SyncStubState(error: SyncStubError(message: "boom"))
            )
            let realStub = StubSyncAdapter(
                id: "stub-real",
                state: SyncStubState(
                    records: [makeRecord(integrationID: "stub-real", sourceRecordID: "r1")]
                )
            )
            let service = UsageSyncService(
                registry: try IntegrationRegistry(adapters: [throwingStub, realStub]),
                repository: repository
            )

            let result = await service.sync()

            #expect(result.failures == [
                UsageSyncFailure(integrationID: "stub-throwing", message: "boom", connectionState: .error),
            ])
            #expect(result.outcomes.map(\.integrationID) == ["stub-real"])
            #expect(result.outcomes.first?.inserted == 1)
            #expect(result.outcomes.first?.updated == 0)

            let records = try await repository.allRecords()
            #expect(records.map(\.sourceRecordID) == ["r1"])
        }
    }

    @Test("Second sync updates instead of duplicating")
    func secondSyncUpdates() async throws {
        try await withRepository { repository in
            let original = makeRecord(integrationID: "stub-real", sourceRecordID: "r1")
            let state = SyncStubState(records: [original])
            let stub = StubSyncAdapter(id: "stub-real", state: state)
            let service = UsageSyncService(
                registry: try IntegrationRegistry(adapters: [stub]),
                repository: repository
            )

            let first = await service.sync()
            #expect(first.outcomes.first?.inserted == 1)
            #expect(first.outcomes.first?.updated == 0)

            state.setRecords([try recordWithInputTokens(original, inputTokens: 999)])
            let second = await service.sync()

            #expect(second.failures.isEmpty)
            #expect(second.outcomes.first?.inserted == 0)
            #expect(second.outcomes.first?.updated == 1)
            #expect(state.fetchCount == 2)
            #expect(try await repository.recordCount() == 1)

            let records = try await repository.allRecords()
            #expect(records.first?.id == original.id)
            #expect(records.first?.inputTokens == 999)
        }
    }

    @Test("Typed sync failures map to safe diagnostic categories")
    func typedFailureMapsCategory() async throws {
        try await withRepository { repository in
            let adapter = TypedSyncFailureAdapter(id: "typed-fail")
            let service = UsageSyncService(
                registry: try IntegrationRegistry(adapters: [adapter]),
                repository: repository
            )

            let result = await service.sync()

            let failure = try #require(result.failures.first)
            #expect(failure.integrationID == "typed-fail")
            #expect(failure.connectionState == .notConnected)
            #expect(failure.errorCategory == .readFailed)
            #expect(!failure.message.contains("/Users/alice/secret"))
        }
    }
}

private nonisolated struct TypedSyncFailureAdapter: UsageSourceAdapter {
    let id: String
    var displayName: String { id }
    let category: IntegrationCategory = .application
    let subcategory: IntegrationSubcategory = .developerTool
    let metadata = IntegrationMetadata(summary: "Typed sync failure fixture")

    var participatesInUsageSync: Bool { true }

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(integrationID: id, status: .supported)
    }

    func capabilities() async -> UsageCapabilities { UsageCapabilities() }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        throw ClaudeCodeExtractionError.readFailed("/Users/alice/secret")
    }
}
