import Foundation

/// Whether and when automatic refresh should run.
///
/// Kept as a value type so interval and boundary behaviour are testable without
/// waiting on timers. The controller uses it to decide whether to schedule.
nonisolated struct RefreshPolicy: Equatable, Sendable {
    /// Seconds between refreshes, or `nil` when automatic refresh is off.
    let interval: TimeInterval?

    init(interval: TimeInterval?) {
        self.interval = interval
    }

    init(settings: AppSettings) {
        interval = settings.automaticDiscoveryEnabled
            ? TimeInterval(settings.refreshInterval.seconds)
            : nil
    }

    var isEnabled: Bool { interval != nil }

    func isDue(lastRefresh: Date?, now: Date) -> Bool {
        guard let interval else { return false }
        guard let lastRefresh else { return true }
        return now.timeIntervalSince(lastRefresh) >= interval
    }
}

/// Runs a refresh action on the configured interval.
///
/// Replacing the policy cancels any pending wait and starts a fresh one, so
/// changing the interval or disabling automatic refresh takes effect
/// immediately instead of after the previous interval elapses.
@MainActor
final class RefreshScheduler {
    private let action: @MainActor () async -> Void
    private var task: Task<Void, Never>?
    private(set) var policy = RefreshPolicy(interval: nil)

    init(action: @escaping @MainActor () async -> Void) {
        self.action = action
    }

    var isRunning: Bool { task != nil }

    func update(policy: RefreshPolicy) {
        self.policy = policy
        task?.cancel()
        task = nil

        guard let interval = policy.interval else { return }

        task = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    break
                }
                guard !Task.isCancelled, let self else { break }
                await self.action()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
