import Foundation

/// Detection-only discovery for the installed Cursor application, CLI, or
/// configuration directory. No file contents are read.
nonisolated struct CursorDiscoveryService: Sendable {
    private let homeDirectory: URL
    private let applicationDirectories: [URL]
    private let environment: [String: String]

    init(
        homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory()),
        applicationDirectories: [URL]? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.homeDirectory = homeDirectory
        self.applicationDirectories = applicationDirectories ?? [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            homeDirectory.appendingPathComponent("Applications", isDirectory: true),
        ]
        self.environment = environment
    }

    func discover() -> LocalIntegrationInstallation {
        let manager = FileManager.default

        for directory in applicationDirectories {
            let appURL = directory.appendingPathComponent("Cursor.app", isDirectory: true)
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: appURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
                return LocalIntegrationInstallation(
                    state: .operational,
                    sourceDirectory: appURL,
                    evidence: [.applicationBundle(path: appURL.path)],
                    limitations: []
                )
            }
        }

        for name in ["cursor-agent", "cursor"] {
            if let executable = LocalCLIExecutableLocator.findExecutable(
                named: name,
                environment: environment,
                homeDirectory: homeDirectory
            ) {
                return LocalIntegrationInstallation(
                    state: .operational,
                    sourceDirectory: executable,
                    evidence: [.configurationDirectory(path: executable.path)],
                    limitations: []
                )
            }
        }

        let configDirectory = homeDirectory.appendingPathComponent(".cursor", isDirectory: true)
        var isDirectory: ObjCBool = false
        if manager.fileExists(atPath: configDirectory.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return LocalIntegrationInstallation(
                state: .operational,
                sourceDirectory: configDirectory,
                evidence: [.configurationDirectory(path: configDirectory.path)],
                limitations: []
            )
        }

        return LocalIntegrationInstallation(state: .notInstalled)
    }
}
