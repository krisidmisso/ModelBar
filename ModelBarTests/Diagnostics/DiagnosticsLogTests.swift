import Foundation
import Testing
@testable import ModelBar

private func tempDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ModelBarDiagnosticsTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

@Suite("DiagnosticsLog")
struct DiagnosticsLogTests {

    @Test("Appends and reads events across instances with owner-only permissions")
    func roundTripAndPermissions() throws {
        let root = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("nested/events.jsonl")
        let event = DiagnosticEvent(
            timestamp: Date(timeIntervalSince1970: 1_800_000_000),
            kind: .refreshStarted
        )

        let writer = DiagnosticsLog(fileURL: url)
        try writer.append(event)

        let reader = DiagnosticsLog(fileURL: url)
        #expect(try reader.events() == [event])
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue
        #expect(permissions == 0o600)
    }

    @Test("Keeps only the newest events at capacity")
    func trimsOldestAtCapacity() throws {
        let root = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let log = DiagnosticsLog(
            fileURL: root.appendingPathComponent("events.jsonl"),
            maxEvents: 2
        )
        let events = (1...3).map {
            DiagnosticEvent(
                timestamp: Date(timeIntervalSince1970: TimeInterval($0)),
                kind: .refreshStarted
            )
        }
        for event in events {
            try log.append(event)
        }
        #expect(try log.events() == Array(events.suffix(2)))
    }

    @Test("Skips malformed lines when reading")
    func skipsMalformedLines() throws {
        let root = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("events.jsonl")
        let first = DiagnosticEvent(
            timestamp: Date(timeIntervalSince1970: 1_800_000_000),
            kind: .refreshStarted
        )
        let second = DiagnosticEvent(
            timestamp: Date(timeIntervalSince1970: 1_800_000_001),
            kind: .appLaunched
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let firstLine = String(decoding: try encoder.encode(first), as: UTF8.self)
        let secondLine = String(decoding: try encoder.encode(second), as: UTF8.self)
        let contents = "\(firstLine)\n{broken\n\n\(secondLine)\n"
        try Data(contents.utf8).write(to: url)

        let log = DiagnosticsLog(fileURL: url)
        #expect(try log.events() == [first, second])
    }

    @Test("Clear removes stored events")
    func clearRemovesEvents() throws {
        let root = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("events.jsonl")
        let log = DiagnosticsLog(fileURL: url)
        try log.append(DiagnosticEvent(kind: .refreshStarted))

        try log.clear()

        #expect(try log.events().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("In-memory mode works without creating files")
    func inMemoryMode() throws {
        let log = DiagnosticsLog.inMemory(maxEvents: 2)
        let events = (1...3).map {
            DiagnosticEvent(
                timestamp: Date(timeIntervalSince1970: TimeInterval($0)),
                kind: .refreshStarted
            )
        }
        for event in events {
            try log.append(event)
        }
        #expect(try log.events() == Array(events.suffix(2)))

        try log.clear()
        #expect(try log.events().isEmpty)
    }

    @Test("Location resolves ModelBar Diagnostics events.jsonl")
    func locationURL() throws {
        let root = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let url = try DiagnosticsLocation.url(in: root)

        #expect(url.path.hasSuffix("/ModelBar/Diagnostics/events.jsonl"))
        var isDirectory: ObjCBool = false
        #expect(
            FileManager.default.fileExists(
                atPath: url.deletingLastPathComponent().path,
                isDirectory: &isDirectory
            )
        )
        #expect(isDirectory.boolValue)
    }
}
