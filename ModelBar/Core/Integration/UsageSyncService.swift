import Foundation

nonisolated struct UsageSyncOutcome: Equatable, Sendable {
    let integrationID: String
    let inserted: Int
    let updated: Int
    let issueSummaries: [String]
    let connectionState: IntegrationConnectionState
}

nonisolated struct UsageSyncFailure: Equatable, Sendable {
    let integrationID: String
    let message: String
    let connectionState: IntegrationConnectionState
    let errorCategory: DiagnosticErrorCategory

    init(
        integrationID: String,
        message: String,
        connectionState: IntegrationConnectionState,
        errorCategory: DiagnosticErrorCategory = .unknown
    ) {
        self.integrationID = integrationID
        self.message = message
        self.connectionState = connectionState
        self.errorCategory = errorCategory
    }
}

nonisolated struct UsageSyncResult: Equatable, Sendable {
    let outcomes: [UsageSyncOutcome]
    let failures: [UsageSyncFailure]
}

/// Persists usage from adapters that opt into sync. Adapters run
/// sequentially in registry order; one adapter throwing never blocks the
/// others, and sync itself never throws.
nonisolated struct UsageSyncService: Sendable {
    let registry: IntegrationRegistry
    let repository: UsageRepository

    init(registry: IntegrationRegistry, repository: UsageRepository) {
        self.registry = registry
        self.repository = repository
    }

    func sync(from: Date = .distantPast, to: Date = .distantFuture) async -> UsageSyncResult {
        var outcomes: [UsageSyncOutcome] = []
        var failures: [UsageSyncFailure] = []

        for adapter in registry.adapters where adapter.participatesInUsageSync {
            do {
                let records = try await adapter.fetchUsage(from: from, to: to)
                let upsertResult = try await repository.upsert(records)
                outcomes.append(
                    UsageSyncOutcome(
                        integrationID: adapter.id,
                        inserted: upsertResult.inserted,
                        updated: upsertResult.updated,
                        issueSummaries: adapter.lastSyncIssueSummaries,
                        connectionState: adapter.defaultConnectionState
                    )
                )
            } catch {
                failures.append(
                    UsageSyncFailure(
                        integrationID: adapter.id,
                        message: error.localizedDescription,
                        connectionState: adapter.defaultConnectionState,
                        errorCategory: DiagnosticErrorClassifier.category(for: error)
                    )
                )
            }
        }

        return UsageSyncResult(outcomes: outcomes, failures: failures)
    }
}
