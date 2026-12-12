import Foundation
import Testing
@testable import ModelBar

@Suite("UsageCapabilities")
struct UsageCapabilitiesTests {

    @Test("Defaults to declaring no capabilities")
    func defaultsToNone() {
        let capabilities = UsageCapabilities()

        #expect(capabilities.supportsLiveUsage == false)
        #expect(capabilities.supportsHistoricalUsage == false)
        #expect(capabilities.supportsTokenBreakdown == false)
        #expect(capabilities.supportsActualCost == false)
        #expect(capabilities.supportsSubscriptionLimits == false)
        #expect(capabilities.supportsProjectAttribution == false)
        #expect(capabilities.supportsSessionAttribution == false)
    }

    @Test("Represents partially supported integrations")
    func partiallySupported() {
        let capabilities = UsageCapabilities(
            supportsHistoricalUsage: true,
            supportsTokenBreakdown: true,
            supportsProjectAttribution: true
        )

        #expect(capabilities.supportsHistoricalUsage)
        #expect(capabilities.supportsTokenBreakdown)
        #expect(capabilities.supportsProjectAttribution)
        #expect(capabilities.supportsActualCost == false)
        #expect(capabilities.supportsLiveUsage == false)
    }
}
