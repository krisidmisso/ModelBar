import Foundation
@testable import ModelBar

/// Creates a disposable SQLite database inside the temporary directory.
struct TestDatabase {
    let directory: URL
    let url: URL

    init(name: String = UUID().uuidString) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ModelBarTests-\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("modelbar.sqlite")
    }

    func open(migrations: [Migration] = SchemaMigrations.v1) async throws -> Database {
        try Database(path: url.path, migrations: migrations)
    }

    func reopen(migrations: [Migration] = SchemaMigrations.v1) async throws -> Database {
        try Database(path: url.path, migrations: migrations)
    }

    func destroy() {
        try? FileManager.default.removeItem(at: directory)
    }
}
