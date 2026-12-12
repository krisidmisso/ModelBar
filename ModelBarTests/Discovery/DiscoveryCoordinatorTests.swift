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
}
