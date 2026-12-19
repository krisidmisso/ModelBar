import Foundation
import Testing
@testable import ModelBar

// MARK: - Fixture adapter

nonisolated struct DiscoveryFakeError: Error, LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

nonisolated struct DiscoveryFakeAdapter: UsageSourceAdapter {
    enum Outcome: Sendable {
        case result(DiscoveryResult)
        case failure(DiscoveryFakeError)
    }

    let id: String
    let displayName: String
    let category: IntegrationCategory
    let subcategory: IntegrationSubcategory
    let metadata: IntegrationMetadata
    let declaredCapabilities: UsageCapabilities
    let outcome: Outcome

    init(
        id: String,
        category: IntegrationCategory = .provider,
        subcategory: IntegrationSubcategory = .provider,
        capabilities: UsageCapabilities = UsageCapabilities(),
        outcome: Outcome
    ) {
        self.id = id
        self.displayName = id.capitalized
        self.category = category
        self.subcategory = subcategory
        self.metadata = IntegrationMetadata(
            vendor: nil,
            summary: "Discovery fixture",
            dataSources: ["fixture"],
            limitations: [],
            requiredPermissions: [],
            documentationURL: nil
        )
        self.declaredCapabilities = capabilities
        self.outcome = outcome
    }

    func discover() async throws -> DiscoveryResult {
        switch outcome {
        case .result(let result):
            return result
        case .failure(let error):
            throw error
        }
    }

    func capabilities() async -> UsageCapabilities {
        declaredCapabilities
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        []
    }
}

private func discoveryResult(
    id: String,
    status: IntegrationStatus,
    capabilities: UsageCapabilities = UsageCapabilities()
) -> DiscoveryResult {
    DiscoveryResult(
        integrationID: id,
        status: status,
        detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
        evidence: [],
        capabilities: capabilities
    )
}

// MARK: - Tests

@Suite("DiscoveryCoordinator")
struct DiscoveryCoordinatorTests {

    @Test("Aggregates every adapter into integrations sorted by identifier")
    func aggregatesAdapters() async throws {
        let alpha = DiscoveryFakeAdapter(
            id: "alpha",
            outcome: .result(discoveryResult(id: "alpha", status: .supported))
        )
        let zeta = DiscoveryFakeAdapter(
            id: "zeta",
            category: .application,
            subcategory: .generalAssistant,
            outcome: .result(discoveryResult(id: "zeta", status: .detected))
        )
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [zeta, alpha])
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.map(\.id) == ["alpha", "zeta"])
        #expect(report.integrations.map(\.category) == [.provider, .application])
        #expect(report.failures.isEmpty)
    }

    @Test("A failing adapter does not hide successful discoveries")
    func isolatesFailures() async throws {
        let good = DiscoveryFakeAdapter(
            id: "good",
            outcome: .result(discoveryResult(id: "good", status: .supported))
        )
        let broken = DiscoveryFakeAdapter(
            id: "broken",
            outcome: .failure(DiscoveryFakeError(message: "boom"))
        )
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [good, broken])
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.map(\.id) == ["broken", "good"])
        #expect(report.failures == [DiscoveryFailure(integrationID: "broken", message: "boom")])

        let failed = report.integrations.first { $0.id == "broken" }
        #expect(failed?.status == .error)
        #expect(failed?.lastErrorMessage == "boom")

        let succeeded = report.integrations.first { $0.id == "good" }
        #expect(succeeded?.status == .supported)
        #expect(succeeded?.lastErrorMessage == nil)
    }

    @Test("Detection is not promoted to support")
    func detectedIsNotSupported() async throws {
        let adapter = DiscoveryFakeAdapter(
            id: "detected",
            outcome: .result(discoveryResult(id: "detected", status: .detected))
        )
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.first?.status == .detected)
        #expect(report.integrations.first?.capabilities == UsageCapabilities())
    }

    @Test("Preserves needs-permission status and declared capabilities")
    func preservesNeedsPermission() async throws {
        let capabilities = UsageCapabilities(supportsHistoricalUsage: true)
        let adapter = DiscoveryFakeAdapter(
            id: "permission",
            capabilities: capabilities,
            outcome: .result(
                discoveryResult(id: "permission", status: .needsPermission, capabilities: capabilities)
            )
        )
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.first?.status == .needsPermission)
        #expect(report.integrations.first?.capabilities.supportsHistoricalUsage == true)
    }

    @Test("Failure keeps declared capabilities but records the error")
    func failureKeepsCapabilities() async throws {
        let capabilities = UsageCapabilities(supportsTokenBreakdown: true)
        let adapter = DiscoveryFakeAdapter(
            id: "flaky",
            capabilities: capabilities,
            outcome: .failure(DiscoveryFakeError(message: "timed out"))
        )
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.first?.capabilities.supportsTokenBreakdown == true)
        #expect(report.integrations.first?.lastErrorMessage == "timed out")
    }

    @Test("Credential evidence carries only a kind, never a value")
    func credentialEvidenceHasNoValue() async throws {
        let evidenceResult = DiscoveryResult(
            integrationID: "openai",
            status: .supported,
            detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
            evidence: [.credentialAvailable(kind: "apiKey")],
            capabilities: UsageCapabilities(supportsHistoricalUsage: true)
        )
        let adapter = DiscoveryFakeAdapter(
            id: "openai",
            outcome: .result(evidenceResult)
        )
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.first?.status == .supported)
        #expect(!String(describing: report).contains("secret"))
        #expect(!String(describing: report).contains("sk-"))
    }

    @Test("Missing required credential marks integration as needs authentication")
    func missingCredentialNeedsAuthentication() async throws {
        let adapter = CredentialRequiringAdapter(
            id: "openai",
            credentialRequirement: CredentialRequirement(kind: "apiKey", label: "API Key"),
            result: discoveryResult(id: "openai", status: .supported)
        )
        let store = InMemoryCredentialStore()
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter]),
            credentialStore: store
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.first?.status == .supported)
        #expect(report.integrations.first?.connectionState == .needsAuthentication)
    }

    @Test("Discovery limitations merge into persisted metadata without duplicates")
    func limitationsMergeIntoMetadata() async throws {
        let adapter = StubLimitationsAdapter()
        let registry = try IntegrationRegistry(adapters: [adapter])

        let report = await DiscoveryCoordinator(registry: registry).discoverAll()

        #expect(report.integrations.first?.metadata.limitations == ["base", "extra"])
    }

    @Test("Discovery source diagnostics persist in metadata")
    func sourceDiagnosticsPersistInMetadata() async throws {
        let adapter = StubSourceAdapter(sourceLocation: "/tmp/opencode.db", sourceVersion: "2.5.1")
        let registry = try IntegrationRegistry(adapters: [adapter])

        let report = await DiscoveryCoordinator(registry: registry).discoverAll()

        let metadata = report.integrations.first?.metadata
        #expect(metadata?.sourceLocation == "/tmp/opencode.db")
        #expect(metadata?.sourceVersion == "2.5.1")
        #expect(metadata?.lastSuccessfulSyncAt == nil)
    }

    @Test("Evidence usage source path fills a missing source location")
    func evidencePathFillsSourceLocation() async throws {
        let adapter = StubSourceAdapter(sourceLocation: nil, sourceVersion: nil)
        let registry = try IntegrationRegistry(adapters: [adapter])

        let report = await DiscoveryCoordinator(registry: registry).discoverAll()

        #expect(report.integrations.first?.metadata.sourceLocation == "/tmp/stub.db")
        #expect(report.integrations.first?.metadata.sourceVersion == nil)
    }

    @Test("Stored required credential marks integration as connected")
    func storedCredentialConnects() async throws {
        let adapter = CredentialRequiringAdapter(
            id: "openai",
            credentialRequirement: CredentialRequirement(kind: "apiKey", label: "API Key"),
            result: discoveryResult(id: "openai", status: .supported)
        )
        let store = InMemoryCredentialStore()
        try await store.storeCredential("secret-value", integrationID: "openai", kind: "apiKey")
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter]),
            credentialStore: store
        )

        let report = await coordinator.discoverAll()

        #expect(report.integrations.first?.connectionState == .connected)
        #expect(!String(describing: report).contains("secret-value"))
    }

    @Test("Typed discovery failures map to safe diagnostic categories")
    func typedFailureMapsCategory() async throws {
        let adapter = DiscoveryTypedFailureAdapter(id: "typed")
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        let report = await coordinator.discoverAll()

        #expect(report.failures.first?.errorCategory == .readFailed)
        #expect(report.integrations.first?.status == .error)
        #expect(!String(describing: report.failures).contains("/Users/alice/secret"))
    }

    @Test("Discovery exposes path-free evidence kinds alongside integrations")
    func discoveryExposesEvidenceKinds() async throws {
        let result = DiscoveryResult(
            integrationID: "path-evidence",
            status: .supported,
            detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
            evidence: [.usageSource(path: "/Users/alice/secret")]
        )
        let adapter = DiscoveryFakeAdapter(id: "path-evidence", outcome: .result(result))
        let coordinator = DiscoveryCoordinator(
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        let report = await coordinator.discoverAll()

        #expect(report.evidenceKindsByIntegration["path-evidence"] == [.usageSource])
        #expect(report.integrations.first?.metadata.sourceLocation == "/Users/alice/secret")
    }
}

nonisolated struct DiscoveryTypedFailureAdapter: UsageSourceAdapter {
    let id: String
    var displayName: String { id }
    let category: IntegrationCategory = .application
    let subcategory: IntegrationSubcategory = .developerTool
    let metadata = IntegrationMetadata(summary: "Typed failure fixture")

    func discover() async throws -> DiscoveryResult {
        throw ClaudeCodeExtractionError.readFailed("/Users/alice/secret")
    }

    func capabilities() async -> UsageCapabilities { UsageCapabilities() }
    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] { [] }
}

nonisolated struct CredentialRequiringAdapter: UsageSourceAdapter {
    let id: String
    let displayName: String
    let category: IntegrationCategory
    let subcategory: IntegrationSubcategory
    let metadata: IntegrationMetadata
    let credentialRequirement: CredentialRequirement?
    let result: DiscoveryResult

    init(
        id: String,
        credentialRequirement: CredentialRequirement?,
        result: DiscoveryResult,
        category: IntegrationCategory = .provider
    ) {
        self.id = id
        self.displayName = id.capitalized
        self.category = category
        self.subcategory = .provider
        self.metadata = IntegrationMetadata(summary: "Credential fixture")
        self.credentialRequirement = credentialRequirement
        self.result = result
    }

    func discover() async throws -> DiscoveryResult { result }
    func capabilities() async -> UsageCapabilities { result.capabilities }
    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] { [] }
}

nonisolated struct StubSourceAdapter: UsageSourceAdapter {
    let id = "stub-source"
    let displayName = "Stub Source"
    let category: IntegrationCategory = .application
    let subcategory: IntegrationSubcategory = .developerTool
    let metadata = IntegrationMetadata(summary: "Stub source fixture")
    let sourceLocation: String?
    let sourceVersion: String?

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(
            integrationID: id,
            status: .supported,
            detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
            evidence: [.usageSource(path: "/tmp/stub.db")],
            capabilities: UsageCapabilities(),
            sourceLocation: sourceLocation,
            sourceVersion: sourceVersion
        )
    }

    func capabilities() async -> UsageCapabilities { UsageCapabilities() }
    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] { [] }
}

nonisolated struct StubLimitationsAdapter: UsageSourceAdapter {
    let id = "stub-limitations"
    let displayName = "Stub Limitations"
    let category: IntegrationCategory = .provider
    let subcategory: IntegrationSubcategory = .provider
    let metadata = IntegrationMetadata(
        summary: "Stub limitations fixture",
        limitations: ["base"]
    )

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(
            integrationID: id,
            status: .detected,
            detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
            evidence: [],
            capabilities: UsageCapabilities(),
            limitations: ["base", "extra"]
        )
    }

    func capabilities() async -> UsageCapabilities { UsageCapabilities() }
    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] { [] }
}
