import Foundation

/// A known application bundle to look for.
nonisolated struct ApplicationProbe: Hashable, Sendable {
    let applicationID: String
    let bundlePath: String
}

nonisolated enum ApplicationAvailability: Equatable, Sendable {
    case installed(path: String)
    case notInstalled
}

nonisolated protocol ApplicationScanning: Sendable {
    func availability(of probe: ApplicationProbe) async -> ApplicationAvailability
}

/// Checks only whether the bundle path exists. It never launches or inspects
/// the application.
nonisolated struct LocalBundleApplicationScanner: ApplicationScanning {
    func availability(of probe: ApplicationProbe) async -> ApplicationAvailability {
        if FileManager.default.fileExists(atPath: probe.bundlePath) {
            return .installed(path: probe.bundlePath)
        }
        return .notInstalled
    }
}
