import Foundation

nonisolated struct DiscoveryFailure: Equatable, Sendable {
    let integrationID: String
    let message: String
}

nonisolated struct DiscoveryReport: Equatable, Sendable {
    /// One integration per registered adapter, including adapters that failed.
    let integrations: [Integration]
    let failures: [DiscoveryFailure]
}

/// Runs discovery for every registered integration adapter.
///
/// Discovery is read-only and failure-isolated: one adapter throwing never
/// prevents other adapters from reporting. Adapters declare their own status;
/// the coordinator never promotes `detected` to `supported`.
nonisolated struct DiscoveryCoordinator: Sendable {
    let registry: IntegrationRegistry

    init(registry: IntegrationRegistry) {
        self.registry = registry
    }

    func discoverAll(now: Date = Date()) async -> DiscoveryReport {
        let adapters = registry.adapters

        var items: [DiscoveryItem] = []
        await withTaskGroup(of: DiscoveryItem.self) { group in
            for adapter in adapters {
                group.addTask {
                    await Self.discover(adapter: adapter, now: now)
                }
            }
            for await item in group {
                items.append(item)
            }
        }

        var integrations: [Integration] = []
        var failures: [DiscoveryFailure] = []
        for item in items {
            switch item {
            case .success(let integration):
                integrations.append(integration)
            case .failure(let integration, let failure):
                integrations.append(integration)
                failures.append(failure)
            }
        }

        integrations.sort { $0.id < $1.id }
        failures.sort { $0.integrationID < $1.integrationID }
        return DiscoveryReport(integrations: integrations, failures: failures)
    }

    private static func discover(
        adapter: any UsageSourceAdapter,
        now: Date
    ) async -> DiscoveryItem {
        do {
            let result = try await adapter.discover()
            return .success(
                Integration(
                    id: adapter.id,
                    displayName: adapter.displayName,
                    category: adapter.category,
                    subcategory: adapter.subcategory,
                    status: result.status,
                    connectionState: .notConnected,
                    metadata: adapter.metadata,
                    capabilities: result.capabilities,
                    lastDiscoveredAt: result.detectedAt
                )
            )
        } catch {
            let capabilities = await adapter.capabilities()
            let message = error.localizedDescription
            let integration = Integration(
                id: adapter.id,
                displayName: adapter.displayName,
                category: adapter.category,
                subcategory: adapter.subcategory,
                status: .error,
                connectionState: .notConnected,
                metadata: adapter.metadata,
                capabilities: capabilities,
                lastDiscoveredAt: now,
                lastErrorMessage: message
            )
            return .failure(
                integration,
                DiscoveryFailure(integrationID: adapter.id, message: message)
            )
        }
    }

    private enum DiscoveryItem: Sendable {
        case success(Integration)
        case failure(Integration, DiscoveryFailure)
    }
}
