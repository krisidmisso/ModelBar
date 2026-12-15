import Foundation
import Testing
@testable import ModelBar

@Suite("DatabaseLocation")
struct DatabaseLocationTests {

    @Test("Creates the ModelBar directory and returns the database file")
    func createsDirectory() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("DatabaseLocationTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let url = try DatabaseLocation.url(in: base)

        #expect(url.lastPathComponent == "modelbar.sqlite")
        #expect(url.deletingLastPathComponent().lastPathComponent == "ModelBar")
        #expect(FileManager.default.fileExists(
            atPath: url.deletingLastPathComponent().path
        ))
    }

    @Test("Is idempotent when the directory already exists")
    func idempotent() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("DatabaseLocationTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let first = try DatabaseLocation.url(in: base)
        let second = try DatabaseLocation.url(in: base)

        #expect(first == second)
    }
}
