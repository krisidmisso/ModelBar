import Foundation

/// Resolves where the local diagnostics log lives.
nonisolated enum DiagnosticsLocation {
    static let directoryName = "Diagnostics"
    static let fileName = "events.jsonl"

    /// Creates `baseDirectory/ModelBar/Diagnostics/` and returns the events file URL.
    static func url(in baseDirectory: URL, fileManager: FileManager = .default) throws -> URL {
        let directory = baseDirectory
            .appendingPathComponent("ModelBar", isDirectory: true)
            .appendingPathComponent(directoryName, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(fileName)
    }

    /// Default location inside Application Support (the app sandbox container
    /// when the app is sandboxed).
    static func defaultURL(fileManager: FileManager = .default) throws -> URL {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return try url(in: base, fileManager: fileManager)
    }
}

/// Local, capped JSONL store for allowlisted diagnostic events.
///
/// A `nil` file URL keeps events only in memory, which UI-testing launches use
/// so they never touch the user's real Application Support directory.
nonisolated final class DiagnosticsLog: @unchecked Sendable {
    private let fileURL: URL?
    private let maxEvents: Int
    private let fileManager: FileManager
    private let lock = NSLock()
    private var memoryEvents: [DiagnosticEvent] = []

    init(
        fileURL: URL? = nil,
        maxEvents: Int = 500,
        fileManager: FileManager = .default
    ) {
        self.fileURL = fileURL
        self.maxEvents = max(0, maxEvents)
        self.fileManager = fileManager
    }

    static func inMemory(maxEvents: Int = 500) -> DiagnosticsLog {
        DiagnosticsLog(fileURL: nil, maxEvents: maxEvents)
    }

    func append(_ event: DiagnosticEvent) throws {
        lock.lock()
        defer { lock.unlock() }

        if let fileURL {
            var events = try readEventsLocked(from: fileURL)
            events.append(event)
            events = Array(events.suffix(maxEvents))
            try writeEventsLocked(events, to: fileURL)
        } else {
            memoryEvents.append(event)
            memoryEvents = Array(memoryEvents.suffix(maxEvents))
        }
    }

    func events() throws -> [DiagnosticEvent] {
        lock.lock()
        defer { lock.unlock() }

        if let fileURL {
            return try readEventsLocked(from: fileURL)
        }
        return memoryEvents
    }

    func clear() throws {
        lock.lock()
        defer { lock.unlock() }

        if let fileURL {
            if fileManager.fileExists(atPath: fileURL.path) {
                try fileManager.removeItem(at: fileURL)
            }
        } else {
            memoryEvents.removeAll()
        }
    }

    private func readEventsLocked(from url: URL) throws -> [DiagnosticEvent] {
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var events: [DiagnosticEvent] = []
        for rawLine in data.split(separator: 0x0A, omittingEmptySubsequences: true) {
            guard let text = String(data: rawLine, encoding: .utf8) else { continue }
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, let lineData = line.data(using: .utf8) else { continue }
            if let event = try? decoder.decode(DiagnosticEvent.self, from: lineData) {
                events.append(event)
            }
        }
        return events
    }

    private func writeEventsLocked(_ events: [DiagnosticEvent], to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]

        var data = Data()
        for event in events {
            data.append(try encoder.encode(event))
            data.append(0x0A)
        }
        try data.write(to: url, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
