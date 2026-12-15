import Foundation

/// Resolves where the local SQLite database lives.
nonisolated enum DatabaseLocation {
    static let directoryName = "ModelBar"
    static let fileName = "modelbar.sqlite"

    /// Creates `ModelBar/modelbar.sqlite` under an injectable base directory.
    static func url(in baseDirectory: URL, fileManager: FileManager = .default) throws -> URL {
        let directory = baseDirectory.appendingPathComponent(directoryName, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(fileName)
    }

    /// Default location inside Application Support (sandbox container when
    /// the app is sandboxed).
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
