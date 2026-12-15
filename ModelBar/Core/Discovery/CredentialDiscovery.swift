import Foundation

/// Identifies a credential to check for. It names the environment variable,
/// never the credential value.
nonisolated struct CredentialProbe: Hashable, Sendable {
    let kind: String
    let environmentVariable: String
}

/// The result of a credential check. There is deliberately no case carrying a
/// credential value.
nonisolated enum CredentialAvailability: Equatable, Sendable {
    case available(kind: String)
    case unavailable(kind: String)
}

nonisolated protocol CredentialDiscovering: Sendable {
    func availability(of probe: CredentialProbe) async -> CredentialAvailability
}

/// Checks whether an environment variable is present and non-empty.
///
/// The value is never returned, logged, or persisted: only availability and
/// the credential kind leave this type.
nonisolated struct EnvironmentCredentialDiscovery: CredentialDiscovering {
    private let environment: [String: String]

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.environment = environment
    }

    func availability(of probe: CredentialProbe) async -> CredentialAvailability {
        guard let value = environment[probe.environmentVariable], !value.isEmpty else {
            return .unavailable(kind: probe.kind)
        }
        return .available(kind: probe.kind)
    }
}
