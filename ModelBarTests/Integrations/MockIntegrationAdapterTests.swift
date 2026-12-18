import Foundation
import Testing
@testable import ModelBar

@Suite("MockIntegrationAdapter")
struct MockIntegrationAdapterTests {

    private let reference = Date(timeIntervalSince1970: 1_760_000_000)

    private func adapter(_ id: String) -> MockIntegrationAdapter {
        MockIntegrationCatalog.adapters(now: reference).first { $0.id == id }!
    }

    @Test("Coding-agent records set application and leave provider and agent nil")
    func applicationNormalization() async throws {
        for definition in MockIntegrationCatalog.definitions(now: reference) {
            let adapter = MockIntegrationAdapter(definition: definition, referenceDate: reference)
            let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

            #expect(!records.isEmpty)
            for record in records {
                #expect(record.integrationID == definition.id)
                #expect(record.application == definition.id)
                #expect(record.provider == nil)
                #expect(record.agent == nil)
                #expect(record.currencyCode == "USD")
                #expect(record.source == adapter.definition.usageSource)
            }
        }
    }

    @Test("Records are ordered newest first and never in the future")
    func ordering() async throws {
        let adapter = adapter("cursor")
        let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        #expect(records.map(\.timestamp) == records.map(\.timestamp).sorted(by: >))
        for record in records {
            #expect(record.timestamp <= reference)
        }
    }

    @Test("Date range filtering is inclusive and excludes other samples")
    func filtering() async throws {
        let adapter = adapter("cursor")
        let sample = adapter.definition.samples[0]
        let expected = reference.addingTimeInterval(-sample.hoursAgo * 3600)

        let records = try await adapter.fetchUsage(
            from: expected.addingTimeInterval(-1),
            to: expected.addingTimeInterval(1)
        )

        #expect(records.count == 1)
        #expect(records.first?.timestamp == expected)
        #expect(records.first?.model == sample.model)
    }

    @Test("Every record's cost type matches its amount")
    func costTypeMatchesAmount() async throws {
        for definition in MockIntegrationCatalog.definitions(now: reference) {
            let adapter = MockIntegrationAdapter(definition: definition, referenceDate: reference)
            let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

            for record in records {
                switch record.costType {
                case .unknown:
                    #expect(record.costUSD == nil)
                case .calculated, .providerReported:
                    #expect(record.costUSD != nil)
                }
            }
        }
    }

    @Test("Needs-permission integrations refuse to fetch usage")
    func permissionRequired() async {
        let definition = MockIntegrationDefinition(
            id: "needs-permission",
            displayName: "Needs Permission",
            category: .application,
            subcategory: .developerTool,
            status: .needsPermission,
            connectionState: .needsAuthentication,
            metadata: IntegrationMetadata(summary: "Requires access."),
            usageSource: .localFile
        )
        let adapter = MockIntegrationAdapter(definition: definition, referenceDate: reference)

        await #expect(throws: MockIntegrationError.permissionRequired("needs-permission")) {
            _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        }
    }

    @Test("Discovery carries mock evidence and declared permissions")
    func discoveryResult() async throws {
        let definition = MockIntegrationDefinition(
            id: "needs-permission",
            displayName: "Needs Permission",
            category: .application,
            subcategory: .developerTool,
            status: .needsPermission,
            connectionState: .needsAuthentication,
            metadata: IntegrationMetadata(
                summary: "Requires access.",
                requiredPermissions: ["File Access"]
            ),
            capabilities: UsageCapabilities(supportsHistoricalUsage: true),
            usageSource: .localFile
        )
        let adapter = MockIntegrationAdapter(definition: definition, referenceDate: reference)
        let result = try await adapter.discover()

        #expect(result.integrationID == "needs-permission")
        #expect(result.status == .needsPermission)
        #expect(result.evidence == [.mock])
        #expect(result.requiredPermissions == ["File Access"])
        #expect(result.capabilities == adapter.definition.capabilities)
    }
}
