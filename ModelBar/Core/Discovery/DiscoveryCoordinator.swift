import Foundation

nonisolated struct DiscoveryFailure: Equatable, Sendable {
    let integrationID: String
    let message: String
    let errorCategory: DiagnosticErrorCategory

    init(
        integrationID: String,
        message: String,
        errorCategory: DiagnosticErrorCategory = .unknown
    ) {
        self.integrationID = integrationID
        self.message = message
        self.errorCategory = errorCategory
    }
}

nonisolated struct DiscoveryReport: Equatable, Sendable {
    /// One integration per registered adapter, including adapters that failed.
    let integrations: [Integration]
    let failures: [DiscoveryFailure]
    /// Allowlisted evidence kinds for successful discoveries, keyed by integration.
    let evidenceKindsByIntegration: [String: [DiagnosticEvidenceKind]]

    init(
        integrations: [Integration],
        failures: [DiscoveryFailure],
        evidenceKindsByIntegration: [String: [DiagnosticEvidenceKind]] = [:]
    ) {
        self.integrations = integrations
        self.failures = failures
        self.evidenceKindsByIntegration = evidenceKindsByIntegration
    }
}

/// Runs discovery for every registered integration adapter.
///
/// Discovery is read-only and failure-isolated: one adapter throwing never
/// prevents other adapters from reporting. Adapters declare their own status;
/// the coordinator never promotes `detected` to `supported`.
nonisolated struct DiscoveryCoordinator: Sendable {
    let registry: IntegrationRegistry
    let credentialStore: (any CredentialStore)?

    init(registry: IntegrationRegistry, credentialStore: (any CredentialStore)? = nil) {
        self.registry = registry
        self.credentialStore = credentialStore
    }

    func discoverAll(now: Date = Date()) async -> DiscoveryReport {
        let adapters = registry.adapters

        var items: [DiscoveryItem] = []
        await withTaskGroup(of: DiscoveryItem.self) { group in
            for adapter in adapters {
                group.addTask {
                    await self.discover(adapter: adapter, now: now)
                }
            }
            for await item in group {
                items.append(item)
            }
        }

        var integrations: [Integration] = []
        var failures: [DiscoveryFailure] = []
        var evidenceKindsByIntegration: [String: [DiagnosticEvidenceKind]] = [:]
        for item in items {
            switch item {
            case .success(let integration, let evidenceKinds):
                integrations.append(integration)
                evidenceKindsByIntegration[integration.id] = evidenceKinds
            case .failure(let integration, let failure):
                integrations.append(integration)
                failures.append(failure)
            }
        }

        integrations.sort { $0.id < $1.id }
        failures.sort { $0.integrationID < $1.integrationID }
        return DiscoveryReport(
            integrations: integrations,
            failures: failures,
            evidenceKindsByIntegration: evidenceKindsByIntegration
        )
    }

    private func discover(
        adapter: any UsageSourceAdapter,
        now: Date
    ) async -> DiscoveryItem {
        do {
            let result = try await adapter.discover()
            let connection = await connectionState(for: adapter)
            var mergedLimitations: [String] = []
            for limitation in adapter.metadata.limitations + result.limitations
            where !mergedLimitations.contains(limitation) {
                mergedLimitations.append(limitation)
            }
            let metadata = IntegrationMetadata(
                vendor: adapter.metadata.vendor,
                summary: adapter.metadata.summary,
                dataSources: adapter.metadata.dataSources,
                limitations: mergedLimitations,
                requiredPermissions: adapter.metadata.requiredPermissions,
                documentationURL: adapter.metadata.documentationURL,
                sourceLocation: result.sourceLocation ?? Self.usageSourcePath(in: result.evidence),
                sourceVersion: result.sourceVersion
            )
            return .success(
                Integration(
                    id: adapter.id,
                    displayName: adapter.displayName,
                    category: adapter.category,
                    subcategory: adapter.subcategory,
                    status: result.status,
                    connectionState: connection,
                    metadata: metadata,
                    capabilities: result.capabilities,
                    lastDiscoveredAt: result.detectedAt
                ),
                DiagnosticEvidenceSummary.kinds(from: result.evidence)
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
                connectionState: .error,
                metadata: adapter.metadata,
                capabilities: capabilities,
                lastDiscoveredAt: now,
                lastErrorMessage: message
            )
            return .failure(
                integration,
                DiscoveryFailure(
                    integrationID: adapter.id,
                    message: message,
                    errorCategory: DiagnosticErrorClassifier.category(for: error)
                )
            )
        }
    }

    private static func usageSourcePath(in evidence: [DiscoveryEvidence]) -> String? {
        for item in evidence {
            if case .usageSource(let path) = item {
                return path
            }
        }
        return nil
    }

    private func connectionState(for adapter: any UsageSourceAdapter) async -> IntegrationConnectionState {
        guard let requirement = adapter.credentialRequirement else {
            return adapter.defaultConnectionState
        }
        guard let credentialStore else { return .needsAuthentication }
        do {
            let has = try await credentialStore.hasCredential(integrationID: adapter.id, kind: requirement.kind)
            return has ? .connected : .needsAuthentication
        } catch {
            return .error
        }
    }

    private enum DiscoveryItem: Sendable {
        case success(Integration, [DiagnosticEvidenceKind])
        case failure(Integration, DiscoveryFailure)
    }
}
