import Foundation

/// Process arguments that switch the app into a deterministic UI-testing mode.
///
/// UI tests launch the real, signed application, so process arguments are the
/// only supported hook. Each UI-testing mode uses a fresh temporary database so
/// tests can never touch the user's real usage, budgets, or settings. A normal
/// launch ignores every option below and keeps the production database path and
/// automatic refresh behaviour.
nonisolated struct LaunchOptions: Equatable, Sendable {
    enum Mode: Equatable, Sendable {
        case normal
        case uiTesting
        case uiTestingEmpty
    }

    static let uiTestingDatabaseDirectoryName = "ModelBarUITests"

    let mode: Mode

    init(mode: Mode) {
        self.mode = mode
    }

    static func parse(arguments: [String] = CommandLine.arguments) -> LaunchOptions {
        if arguments.contains("--ui-testing-empty") {
            return LaunchOptions(mode: .uiTestingEmpty)
        }
        if arguments.contains("--ui-testing") {
            return LaunchOptions(mode: .uiTesting)
        }
        return LaunchOptions(mode: .normal)
    }

    var isUITesting: Bool { mode != .normal }

    /// Seeded mode exercises populated screens; empty mode proves empty states.
    var seedsSampleData: Bool { mode == .uiTesting }

    /// Timers are disabled under UI testing so refreshes cannot race assertions.
    var automaticallyRefreshes: Bool { !isUITesting }

    /// A fresh database inside `baseDirectory`, or `nil` outside UI testing.
    ///
    /// Any previous test database is removed first so every launch starts from
    /// an empty schema.
    func databaseURL(
        in baseDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> URL? {
        guard isUITesting else { return nil }

        let directory = baseDirectory.appendingPathComponent(
            Self.uiTestingDatabaseDirectoryName,
            isDirectory: true
        )
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(DatabaseLocation.fileName)
    }

    /// The temporary database used by a UI-test launch, or `nil` otherwise.
    func temporaryDatabaseURL(
        in baseDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) throws -> URL? {
        try databaseURL(in: baseDirectory, fileManager: fileManager)
    }
}
