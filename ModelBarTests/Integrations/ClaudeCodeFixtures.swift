import Foundation
@testable import ModelBar

/// Synthetic Claude Code home directory fixture. Never touches real tool data.
struct ClaudeCodeFixture {
    let root: URL
    let home: URL
    let isolatedPath: URL
    let configRoot: URL
    let sessionsRoot: URL
    let usesOverride: Bool

    init(
        name: String = UUID().uuidString,
        useOverride: Bool = true,
        configDirectoryName: String = "claude config ünïcode"
    ) throws {
        let manager = FileManager.default
        root = manager.temporaryDirectory
            .appendingPathComponent("ClaudeCodeFixture-\(name)-\(UUID().uuidString)", isDirectory: true)
        home = root.appendingPathComponent("home", isDirectory: true)
        isolatedPath = root.appendingPathComponent("emptybin", isDirectory: true)
        usesOverride = useOverride
        configRoot = useOverride
            ? root.appendingPathComponent(configDirectoryName, isDirectory: true)
            : home.appendingPathComponent(".claude", isDirectory: true)
        sessionsRoot = configRoot.appendingPathComponent("projects", isDirectory: true)
        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        try manager.createDirectory(at: isolatedPath, withIntermediateDirectories: true)
    }

    var environment: [String: String] {
        var env = ["PATH": isolatedPath.path]
        if usesOverride {
            env["CLAUDE_CONFIG_DIR"] = configRoot.path
        }
        return env
    }

    func discovery() -> ClaudeCodeDiscoveryService {
        ClaudeCodeDiscoveryService(homeDirectory: home, environment: environment)
    }

    func extractor() -> ClaudeCodeUsageExtractor {
        ClaudeCodeUsageExtractor(discovery: discovery())
    }

    func adapter() -> ClaudeCodeAdapter {
        let discovery = discovery()
        return ClaudeCodeAdapter(
            discovery: discovery,
            extractor: ClaudeCodeUsageExtractor(discovery: discovery)
        )
    }

    func createConfigDirectory() throws {
        try FileManager.default.createDirectory(at: configRoot, withIntermediateDirectories: true)
    }

    func createSessionsRoot() throws {
        try FileManager.default.createDirectory(at: sessionsRoot, withIntermediateDirectories: true)
    }

    @discardableResult
    func writeSession(project: String, fileName: String = "session.jsonl", lines: [String]) throws -> URL {
        let directory = sessionsRoot.appendingPathComponent(project, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(fileName)
        let contents = lines.joined(separator: "\n") + "\n"
        try Data(contents.utf8).write(to: url)
        return url
    }

    func destroy() {
        try? FileManager.default.removeItem(at: root)
    }
}

struct ClaudeCodeTestClock {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let baseTimestamp = "2026-12-18T10:00:00.000Z"
}

enum ClaudeCodeFixtureLines {
    static func json(_ object: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    static func usage(
        input: Int? = 100,
        output: Int? = 50,
        cacheCreation: Int? = 20,
        cacheRead: Int? = 30
    ) -> [String: Any] {
        var usage: [String: Any] = [:]
        if let input { usage["input_tokens"] = input }
        if let output { usage["output_tokens"] = output }
        if let cacheCreation { usage["cache_creation_input_tokens"] = cacheCreation }
        if let cacheRead { usage["cache_read_input_tokens"] = cacheRead }
        return usage
    }

    static func assistant(
        type: String = "assistant",
        sessionId: String? = "s1",
        uuid: String? = "uuid-1",
        timestamp: String? = ClaudeCodeTestClock.baseTimestamp,
        cwd: String? = nil,
        requestId: String? = nil,
        messageId: String? = "msg-1",
        model: String? = "claude-sonnet-4-5",
        usage: [String: Any]? = ClaudeCodeFixtureLines.usage()
    ) -> String {
        var root: [String: Any] = ["type": type]
        if let sessionId { root["sessionId"] = sessionId }
        if let uuid { root["uuid"] = uuid }
        if let timestamp { root["timestamp"] = timestamp }
        if let cwd { root["cwd"] = cwd }
        if let requestId { root["requestId"] = requestId }

        var message: [String: Any] = [:]
        if let messageId { message["id"] = messageId }
        if let model { message["model"] = model }
        if let usage { message["usage"] = usage }
        if !message.isEmpty {
            root["message"] = message
        }
        return json(root)
    }
}
