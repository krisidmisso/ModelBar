import Foundation

/// Shared installation state for local CLI/file-based integrations.
nonisolated enum LocalIntegrationState: Equatable, Sendable {
    case notInstalled
    case installedNoUsage
    case operational
    case permissionDenied
}

/// Result of local installation discovery.
nonisolated struct LocalIntegrationInstallation: Equatable, Sendable {
    let state: LocalIntegrationState
    let sourceDirectory: URL?
    let evidence: [DiscoveryEvidence]
    let limitations: [String]

    init(
        state: LocalIntegrationState,
        sourceDirectory: URL? = nil,
        evidence: [DiscoveryEvidence] = [],
        limitations: [String] = []
    ) {
        self.state = state
        self.sourceDirectory = sourceDirectory
        self.evidence = evidence
        self.limitations = limitations
    }
}

/// Locates usage files under a root directory.
nonisolated enum LocalUsageFileDiscovery {

    /// Recursively finds regular files with the given extension (case-insensitive),
    /// sorted by standardized path.
    static func files(under root: URL, pathExtension: String) throws -> [URL] {
        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        guard let enumerator = manager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            throw CocoaError(.fileReadUnknown)
        }

        let targetExtension = pathExtension.lowercased()
        var matches: [URL] = []
        for case let url as URL in enumerator {
            guard url.pathExtension.lowercased() == targetExtension else { continue }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            matches.append(url)
        }
        return matches.sorted { $0.standardizedFileURL.path < $1.standardizedFileURL.path }
    }
}

/// Finds CLI executables on PATH or in `~/.local/bin` without spawning them.
nonisolated enum LocalCLIExecutableLocator {

    static func findExecutable(
        named name: String,
        environment: [String: String],
        homeDirectory: URL
    ) -> URL? {
        var directories: [URL] = []
        if let path = environment["PATH"], !path.isEmpty {
            directories += path.split(separator: ":").map {
                URL(fileURLWithPath: String($0), isDirectory: true)
            }
        }
        directories.append(homeDirectory.appendingPathComponent(".local/bin", isDirectory: true))

        let manager = FileManager.default
        var seen = Set<String>()
        for directory in directories {
            let candidate = directory.appendingPathComponent(name)
            guard seen.insert(candidate.standardizedFileURL.path).inserted else { continue }
            let values = try? candidate.resourceValues(forKeys: [.isRegularFileKey, .isExecutableKey])
            if values?.isRegularFile == true, values?.isExecutable == true, manager.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }
}

/// Parses ISO-8601 timestamps with or without fractional seconds and offsets.
nonisolated enum LocalUsageDateParser {

    static func parseISO8601(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        fractional.timeZone = TimeZone(secondsFromGMT: 0)
        if let date = fractional.date(from: trimmed) {
            return date
        }

        let whole = ISO8601DateFormatter()
        whole.formatOptions = [.withInternetDateTime]
        whole.timeZone = TimeZone(secondsFromGMT: 0)
        return whole.date(from: trimmed)
    }
}
