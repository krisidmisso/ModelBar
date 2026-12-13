import Foundation
import Testing
@testable import ModelBar

@Suite("MockIntegrationAdapter")
struct MockIntegrationAdapterTests {

    private let reference = Date(timeIntervalSince1970: 1_760_000_000)

    private func adapter(_ id: String) -> MockIntegrationAdapter {
        MockIntegrationCatalog.adapters(now: reference).first { $0.id == id }!
    }

    @Test("Provider records are normalized with provider attribution")
    func providerNormalization() async throws {
        let adapter = adapter("openai")
        let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        #expect(!records.isEmpty)
        for record in records {
            #expect(record.integrationID == "openai")
            #expect(record.provider == "openai")
            #expect(record.application == nil)
            #expect(record.agent == nil)
            #expect(record.currencyCode == "USD")
            #expect(record.source == adapter.definition.usageSource)
        }
    }

    @Test("Application records set application and leave provider and agent nil")
    func applicationNormalization() async throws {
        let adapter = adapter("cursor")
        let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        #expect(!records.isEmpty)
        for record in records {
            #expect(record.integrationID == "cursor")
            #expect(record.application == "cursor")
            #expect(record.provider == nil)
            #expect(record.agent == nil)
        }
    }

    @Test("Agent records set agent and leave provider and application nil")
    func agentNormalization() async throws {
        let adapter = adapter("hermes-agent")
        let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        #expect(!records.isEmpty)
        for record in records {
            #expect(record.integrationID == "hermes-agent")
            #expect(record.agent == "hermes-agent")
            #expect(record.provider == nil)
            #expect(record.application == nil)
        }
    }

    @Test("Records are ordered newest first and never in the future")
    func ordering() async throws {
        let adapter = adapter("openai")
        let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        #expect(records.map(\.timestamp) == records.map(\.timestamp).sorted(by: >))
        for record in records {
            #expect(record.timestamp <= reference)
        }
    }

    @Test("Date range filtering is inclusive and excludes other samples")
    func filtering() async throws {
        let adapter = adapter("openai")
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
            guard definition.status == .supported
                || definition.status == .partiallySupported else { continue }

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

    @Test("Detected and unsupported integrations expose no usage")
    func noUsageWithoutSupport() async throws {
        for id in ["claude-desktop", "openclaw", "perplexity"] {
            let records = try await adapter(id).fetchUsage(from: .distantPast, to: .distantFuture)
            #expect(records.isEmpty)
        }
    }

    @Test("Needs-permission integrations refuse to fetch usage")
    func permissionRequired() async {
        await #expect(throws: MockIntegrationError.permissionRequired("chatgpt-desktop")) {
            _ = try await adapter("chatgpt-desktop")
                .fetchUsage(from: .distantPast, to: .distantFuture)
        }
    }

    @Test("Discovery carries mock evidence and declared permissions")
    func discoveryResult() async throws {
        let adapter = adapter("chatgpt-desktop")
        let result = try await adapter.discover()

        #expect(result.integrationID == "chatgpt-desktop")
        #expect(result.status == .needsPermission)
        #expect(result.evidence == [.mock])
        #expect(result.requiredPermissions == adapter.definition.metadata.requiredPermissions)
        #expect(result.capabilities == adapter.definition.capabilities)
    }
}
