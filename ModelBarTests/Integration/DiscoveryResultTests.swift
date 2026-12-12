import Foundation
import Testing
@testable import ModelBar

@Suite("DiscoveryResult")
struct DiscoveryResultTests {

    private func makeResult() -> DiscoveryResult {
        DiscoveryResult(
            integrationID: "openai",
            status: .partiallySupported,
            detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
            evidence: [
                .applicationBundle(path: "/Applications/Example.app"),
                .configurationDirectory(path: "~/.config/example"),
                .credentialAvailable(kind: "apiKey"),
                .usageSource(path: "~/.config/example/usage.db"),
            ],
            capabilities: UsageCapabilities(supportsHistoricalUsage: true, supportsTokenBreakdown: true),
            limitations: ["No subscription limits"],
            requiredPermissions: ["Usage API access"]
        )
    }

    @Test("Preserves detection, capabilities, and limitations")
    func preservesFields() {
        let result = makeResult()

        #expect(result.status == .partiallySupported)
        #expect(result.evidence.count == 4)
        #expect(result.capabilities.supportsHistoricalUsage)
        #expect(result.capabilities.supportsActualCost == false)
        #expect(result.limitations == ["No subscription limits"])
        #expect(result.requiredPermissions == ["Usage API access"])
    }

    @Test("Round-trips evidence without credential values")
    func codableRoundTrip() throws {
        let result = makeResult()

        let data = try JSONEncoder().encode(result)
        let decoded = try JSONDecoder().decode(DiscoveryResult.self, from: data)

        #expect(decoded == result)
    }
}
