import Foundation

nonisolated enum FileChangeEvent: String, Sendable {
    case created
    case modified
    case deleted
}

nonisolated struct FileChange: Equatable, Sendable {
    let path: String
    let event: FileChangeEvent
}

/// Abstraction over monitoring local usage files. Milestone 1 ships no real
/// watcher; the mock emits recorded changes and finishes.
nonisolated protocol FileWatching: Sendable {
    func watch(paths: [String]) -> AsyncStream<FileChange>
}

nonisolated struct MockFileWatchService: FileWatching {
    let changes: [FileChange]

    init(changes: [FileChange] = []) {
        self.changes = changes
    }

    func watch(paths: [String]) -> AsyncStream<FileChange> {
        AsyncStream { continuation in
            for change in changes {
                continuation.yield(change)
            }
            continuation.finish()
        }
    }
}
