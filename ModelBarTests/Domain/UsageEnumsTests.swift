import Foundation
import Testing
@testable import ModelBar

@Suite("Usage enums")
struct UsageEnumsTests {

    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(T.self, from: data)
    }

    @Test("Cost types round-trip", arguments: CostType.allCases)
    func costTypeRoundTrip(_ value: CostType) throws {
        #expect(try roundTrip(value) == value)
    }

    @Test("Usage sources include the mock source and round-trip", arguments: UsageSource.allCases)
    func usageSourceRoundTrip(_ value: UsageSource) throws {
        #expect(try roundTrip(value) == value)
    }

    @Test("Reconciliation states round-trip", arguments: ReconciliationStatus.allCases)
    func reconciliationRoundTrip(_ value: ReconciliationStatus) throws {
        #expect(try roundTrip(value) == value)
    }

    @Test("Integration categories are provider, application, and agent")
    func integrationCategories() {
        #expect(IntegrationCategory.allCases == [.provider, .application, .agent])
    }

    @Test("Integration statuses cover every documented state")
    func integrationStatuses() {
        #expect(IntegrationStatus.allCases == [
            .notDetected,
            .detected,
            .supported,
            .partiallySupported,
            .needsPermission,
            .unsupported,
            .error,
        ])
    }

    @Test("Mock usage source exists")
    func mockSourceExists() {
        #expect(UsageSource.mock.rawValue == "mock")
    }
}
