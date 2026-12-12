import Foundation

/// A configuration location to look for.
nonisolated struct ConfigurationProbe: Hashable, Sendable {
    let integrationID: String
    let directoryPath: String
    /// When set, the directory must contain this file to count as found.
    let fileName: String?

    init(integrationID: String, directoryPath: String, fileName: String? = nil) {
        self.integrationID = integrationID
        self.directoryPath = directoryPath
        self.fileName = fileName
    }
}

nonisolated enum ConfigurationAvailability: Equatable, Sendable {
    case found(path: String)
    case notFound
}

nonisolated protocol ConfigurationScanning: Sendable {
    func availability(of probe: ConfigurationProbe) async -> ConfigurationAvailability
}

/// Checks for configuration directories and optional files without reading
/// their contents or modifying anything.
nonisolated struct LocalDirectoryConfigurationScanner: ConfigurationScanning {
    func availability(of probe: ConfigurationProbe) async -> ConfigurationAvailability {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(
            atPath: probe.directoryPath,
            isDirectory: &isDirectory
        ), isDirectory.boolValue else {
            return .notFound
        }

        if let fileName = probe.fileName {
            let filePath = URL(fileURLWithPath: probe.directoryPath)
                .appendingPathComponent(fileName)
                .path
            guard FileManager.default.fileExists(atPath: filePath) else {
                return .notFound
            }
            return .found(path: filePath)
        }

        return .found(path: probe.directoryPath)
    }
}
