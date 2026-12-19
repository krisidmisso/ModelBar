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
    /// sorted by standardized path. Symlinked roots, directories, and files are
    /// followed. Directory read failures propagate so callers never mistake an
    /// unreadable subtree for an empty one.
    static func files(under root: URL, pathExtension: String) throws -> [URL] {
        let manager = FileManager.default
        let rootResolved = root.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: rootResolved.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        guard manager.isReadableFile(atPath: rootResolved.path) else {
            throw CocoaError(.fileReadNoPermission)
        }

        let targetExtension = pathExtension.lowercased()
        var matches: [URL] = []
        var visitedDirectories = Set<String>()

        func collect(in directory: URL) throws {
            let resolvedDirectory = directory.resolvingSymlinksInPath().standardizedFileURL
            guard visitedDirectories.insert(resolvedDirectory.path).inserted else { return }

            let entries = try manager.contentsOfDirectory(
                at: resolvedDirectory,
                includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
                options: []
            )
            for entry in entries {
                let resolvedEntry = entry.resolvingSymlinksInPath()
                let values = try resolvedEntry.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
                if values.isDirectory == true {
                    try collect(in: resolvedEntry)
                } else if values.isRegularFile == true {
                    guard entry.pathExtension.lowercased() == targetExtension else { continue }
                    matches.append(entry)
                }
            }
        }

        try collect(in: rootResolved)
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
            let resolved = candidate.resolvingSymlinksInPath()
            let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .isExecutableKey])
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
