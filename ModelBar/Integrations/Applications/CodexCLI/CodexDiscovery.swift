import Foundation

/// Read-only discovery for local Codex CLI installs and session logs.
nonisolated struct CodexCLIDiscoveryService: Sendable {
    private let homeDirectory: URL
    private let environment: [String: String]

    init(
        homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory()),
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.homeDirectory = homeDirectory
        self.environment = environment
    }

    func discover() -> LocalIntegrationInstallation {
        let configRoot: URL
        if let override = environment["CODEX_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !override.isEmpty {
            configRoot = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            configRoot = homeDirectory.appendingPathComponent(".codex", isDirectory: true)
        }
        let sessionsRoot = configRoot.appendingPathComponent("sessions", isDirectory: true)

        let manager = FileManager.default
        let cliExecutable = LocalCLIExecutableLocator.findExecutable(
            named: "codex",
            environment: environment,
            homeDirectory: homeDirectory
        )

        var configIsDirectory: ObjCBool = false
        let configExists = manager.fileExists(atPath: configRoot.path, isDirectory: &configIsDirectory)
        if configExists {
            guard configIsDirectory.boolValue, manager.isReadableFile(atPath: configRoot.path) else {
                return permissionDenied()
            }
        }

        var sessionsIsDirectory: ObjCBool = false
        let sessionsExists = manager.fileExists(atPath: sessionsRoot.path, isDirectory: &sessionsIsDirectory)

        guard configExists || cliExecutable != nil else {
            return LocalIntegrationInstallation(state: .notInstalled)
        }

        if sessionsExists {
            guard sessionsIsDirectory.boolValue, manager.isReadableFile(atPath: sessionsRoot.path) else {
                return permissionDenied()
            }
            do {
                let files = try LocalUsageFileDiscovery.files(under: sessionsRoot, pathExtension: "jsonl")
                if !files.isEmpty {
                    return LocalIntegrationInstallation(
                        state: .operational,
                        sourceDirectory: sessionsRoot,
                        evidence: [.usageSource(path: sessionsRoot.path)],
                        limitations: []
                    )
                }
            } catch {
                return permissionDenied()
            }
        }

        var evidence: [DiscoveryEvidence] = []
        if configExists {
            evidence.append(.configurationDirectory(path: configRoot.path))
        }
        return LocalIntegrationInstallation(
            state: .installedNoUsage,
            sourceDirectory: sessionsRoot,
            evidence: evidence,
            limitations: []
        )
    }

    private func permissionDenied() -> LocalIntegrationInstallation {
        LocalIntegrationInstallation(
            state: .permissionDenied,
            sourceDirectory: nil,
            evidence: [],
            limitations: ["Codex CLI session directory is not readable."]
        )
    }
}
