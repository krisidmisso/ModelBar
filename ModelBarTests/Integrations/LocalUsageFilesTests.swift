import Foundation
import Testing
@testable import ModelBar

@Suite("LocalUsageFiles")
struct LocalUsageFilesTests {

    private func makeTempDirectory(name: String = UUID().uuidString) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalUsageFilesTests-\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func write(_ string: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(string.utf8).write(to: url)
    }

    @Test("JSONL reader returns trimmed non-empty lines in order")
    func jsonlReaderReturnsTrimmedNonEmptyLines() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("session.jsonl")
        try Data("  first  \r\n\r\n\tsecond\t\n   \nthird\n".utf8).write(to: file)

        let lines = try LocalJSONLReader.readLines(at: file)

        #expect(lines.map { String(decoding: $0, as: UTF8.self) } == ["first", "second", "third"])
    }

    @Test("JSONL reader throws for a missing file")
    func jsonlReaderThrowsForMissingFile() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("does-not-exist-\(UUID().uuidString).jsonl")

        #expect(throws: (any Error).self) {
            try LocalJSONLReader.readLines(at: missing)
        }
    }

    @Test("Recursive discovery is sorted and filters by extension")
    func recursiveDiscoveryIsSortedAndFiltersExtension() throws {
        let root = try makeTempDirectory(name: "space ünïcode root")
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = root.appendingPathComponent("project with spaces/ünïcode", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        let a = root.appendingPathComponent("z.jsonl")
        let b = nested.appendingPathComponent("a.JSONL")
        let c = root.appendingPathComponent("ignored.json")
        try write("{}\n", to: a)
        try write("{}\n", to: b)
        try write("{}\n", to: c)

        let found = try LocalUsageFileDiscovery.files(under: root, pathExtension: "jsonl")

        #expect(found.map(\.standardizedFileURL.path) == [
            b.standardizedFileURL.path,
            a.standardizedFileURL.path,
        ].sorted())
    }

    @Test("Executable lookup searches PATH and local bin fallback")
    func executableLookupSearchesPathAndLocalBin() throws {
        let root = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let home = root.appendingPathComponent("home", isDirectory: true)
        let bin = root.appendingPathComponent("pathbin", isDirectory: true)
        let localBin = home.appendingPathComponent(".local/bin", isDirectory: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: localBin, withIntermediateDirectories: true)

        let executable = bin.appendingPathComponent("claude")
        try Data("#!/bin/sh\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let nonExecutable = bin.appendingPathComponent("codex")
        try Data("#!/bin/sh\n".utf8).write(to: nonExecutable)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: nonExecutable.path)

        let found = LocalCLIExecutableLocator.findExecutable(
            named: "claude",
            environment: ["PATH": bin.path],
            homeDirectory: home
        )
        #expect(found?.standardizedFileURL.path == executable.standardizedFileURL.path)

        let notFound = LocalCLIExecutableLocator.findExecutable(
            named: "codex",
            environment: ["PATH": bin.path],
            homeDirectory: home
        )
        #expect(notFound == nil)

        let localExecutable = localBin.appendingPathComponent("codex")
        try Data("#!/bin/sh\n".utf8).write(to: localExecutable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: localExecutable.path)
        let foundFallback = LocalCLIExecutableLocator.findExecutable(
            named: "codex",
            environment: ["PATH": bin.path],
            homeDirectory: home
        )
        #expect(foundFallback?.standardizedFileURL.path == localExecutable.standardizedFileURL.path)
    }

    @Test("Date parser handles fractional seconds and offsets")
    func dateParserHandlesFractionalSecondsAndOffsets() throws {
        let fractional = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T10:11:12.345Z"))
        let whole = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T10:11:12Z"))
        let offset = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T11:11:12+01:00"))

        #expect(whole == offset)
        #expect(abs(fractional.timeIntervalSince(whole) - 0.345) < 0.001)
        #expect(LocalUsageDateParser.parseISO8601("not a date") == nil)
    }

    @Test("Recursive discovery throws when a nested directory is unreadable")
    func recursiveDiscoveryThrowsWhenNestedDirectoryIsUnreadable() throws {
        let manager = FileManager.default
        let root = try makeTempDirectory(name: "unreadable")
        let blocked = root.appendingPathComponent("blocked", isDirectory: true)
        try manager.createDirectory(at: blocked, withIntermediateDirectories: true)
        try write("{}\n", to: blocked.appendingPathComponent("a.jsonl"))
        try manager.setAttributes([.posixPermissions: 0o000], ofItemAtPath: blocked.path)
        defer {
            try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: blocked.path)
            try? manager.removeItem(at: root)
        }

        #expect(throws: (any Error).self) {
            try LocalUsageFileDiscovery.files(under: root, pathExtension: "jsonl")
        }
    }

    @Test("Recursive discovery follows symlinked files, directories, and roots")
    func recursiveDiscoveryFollowsSymlinkedFilesAndDirectories() throws {
        let manager = FileManager.default
        let root = try makeTempDirectory(name: "symlink-root")
        let external = try makeTempDirectory(name: "symlink-external")
        let nestedExternal = try makeTempDirectory(name: "symlink-nested")
        let rootAlias = manager.temporaryDirectory
            .appendingPathComponent("LocalUsageFilesTests-alias-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? manager.removeItem(at: root)
            try? manager.removeItem(at: external)
            try? manager.removeItem(at: nestedExternal)
            try? manager.removeItem(at: rootAlias)
        }

        let targetFile = external.appendingPathComponent("target.jsonl")
        try write("{}\n", to: targetFile)
        let linkedFile = root.appendingPathComponent("link.jsonl")
        try manager.createSymbolicLink(at: linkedFile, withDestinationURL: targetFile)

        let nestedFile = nestedExternal.appendingPathComponent("nested.jsonl")
        try write("{}\n", to: nestedFile)
        let linkedDirectory = root.appendingPathComponent("linkedDir", isDirectory: true)
        try manager.createSymbolicLink(at: linkedDirectory, withDestinationURL: nestedExternal)

        try manager.createSymbolicLink(at: rootAlias, withDestinationURL: root)

        let found = try LocalUsageFileDiscovery.files(under: root, pathExtension: "jsonl")
        #expect(Set(found.map(\.lastPathComponent)) == ["link.jsonl", "nested.jsonl"])

        let foundViaAlias = try LocalUsageFileDiscovery.files(under: rootAlias, pathExtension: "jsonl")
        #expect(Set(foundViaAlias.map(\.lastPathComponent)) == ["link.jsonl", "nested.jsonl"])
    }

    @Test("Executable lookup follows symlinked binaries")
    func executableLookupFollowsSymlink() throws {
        let manager = FileManager.default
        let root = try makeTempDirectory(name: "symlink-exe")
        defer { try? manager.removeItem(at: root) }
        let home = root.appendingPathComponent("home", isDirectory: true)
        let bin = root.appendingPathComponent("bin", isDirectory: true)
        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        try manager.createDirectory(at: bin, withIntermediateDirectories: true)

        let realExecutable = bin.appendingPathComponent("real-claude")
        try Data("#!/bin/sh\n".utf8).write(to: realExecutable)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: realExecutable.path)
        let linkedExecutable = bin.appendingPathComponent("claude")
        try manager.createSymbolicLink(at: linkedExecutable, withDestinationURL: realExecutable)

        let found = LocalCLIExecutableLocator.findExecutable(
            named: "claude",
            environment: ["PATH": bin.path],
            homeDirectory: home
        )

        #expect(found?.standardizedFileURL.path == linkedExecutable.standardizedFileURL.path)
    }

    @Test("Issue summaries group reasons in fixed order")
    func issueSummariesGroupReasonsInFixedOrder() {
        let issues: [LocalUsageIssue] = [
            LocalUsageIssue(fileName: "a.jsonl", line: 3, reason: .invalidTokenCount),
            LocalUsageIssue(fileName: "a.jsonl", line: 1, reason: .malformedLine),
            LocalUsageIssue(fileName: "b.jsonl", line: 9, reason: .missingTimestamp),
            LocalUsageIssue(fileName: "c.jsonl", line: 2, reason: .malformedLine),
            LocalUsageIssue(fileName: "c.jsonl", line: 5, reason: .missingTokenData),
        ]

        let summaries = LocalUsageIssueSummaries.summaries(for: issues, integrationName: "Claude Code")

        #expect(summaries == [
            "2 record(s) skipped or flagged during Claude Code extraction (malformed line)",
            "1 record(s) skipped or flagged during Claude Code extraction (missing timestamp)",
            "1 record(s) skipped or flagged during Claude Code extraction (invalid token count)",
            "1 record(s) skipped or flagged during Claude Code extraction (missing token data)",
        ])
    }
}
