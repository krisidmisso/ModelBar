import Foundation
import Testing
@testable import ModelBar

@Suite("RefreshPolicy")
struct RefreshPolicyTests {

    @Test("The interval follows the settings and is disabled when discovery is off")
    func intervalFromSettings() {
        let enabled = RefreshPolicy(
            settings: AppSettings(automaticDiscoveryEnabled: true, refreshInterval: .fifteenMinutes)
        )
        #expect(enabled.interval == 900)
        #expect(enabled.isEnabled)

        let disabled = RefreshPolicy(
            settings: AppSettings(automaticDiscoveryEnabled: false, refreshInterval: .fifteenMinutes)
        )
        #expect(disabled.interval == nil)
        #expect(!disabled.isEnabled)
    }

    @Test("A missing last refresh is always due")
    func missingLastRefreshIsDue() {
        let policy = RefreshPolicy(interval: 900)
        #expect(policy.isDue(lastRefresh: nil, now: Date(timeIntervalSince1970: 1_000)))
    }

    @Test("Due time is inclusive at the interval boundary")
    func dueBoundary() {
        let policy = RefreshPolicy(interval: 900)
        let now = Date(timeIntervalSince1970: 10_000_000)

        #expect(!policy.isDue(lastRefresh: now.addingTimeInterval(-899), now: now))
        #expect(policy.isDue(lastRefresh: now.addingTimeInterval(-900), now: now))
        #expect(policy.isDue(lastRefresh: now.addingTimeInterval(-901), now: now))
    }

    @Test("A disabled policy is never due")
    func disabledNeverDue() {
        let policy = RefreshPolicy(interval: nil)
        #expect(!policy.isDue(lastRefresh: nil, now: Date()))
        #expect(!policy.isDue(lastRefresh: Date(timeIntervalSince1970: 0), now: Date()))
    }

    @MainActor
    @Test("The scheduler runs while an interval exists and stops when disabled")
    func schedulerLifecycle() {
        let scheduler = RefreshScheduler(action: {})

        scheduler.update(policy: RefreshPolicy(interval: 60))
        #expect(scheduler.isRunning)

        scheduler.update(policy: RefreshPolicy(interval: nil))
        #expect(!scheduler.isRunning)

        scheduler.stop()
        #expect(!scheduler.isRunning)
    }
}
