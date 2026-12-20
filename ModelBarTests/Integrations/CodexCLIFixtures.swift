import Foundation
@testable import ModelBar

/// Synthetic Codex CLI home directory fixture. Never touches real tool data.
struct CodexCLIFixture {
    let root: URL
    let home: URL
    let isolatedPath: URL
    let configRoot: URL
    let sessionsRoot: URL
    let usesOverride: Bool

    init(
        name: String = UUID().uuidString,
        useOverride: Bool = true,
        configDirectoryName: String = "codex home ünïcode"
    ) throws {
        let manager = FileManager.default
        root = manager.temporaryDirectory
            .appendingPathComponent("CodexCLIFixture-\(name)-\(UUID().uuidString)", isDirectory: true)
        home = root.appendingPathComponent("home", isDirectory: true)
        isolatedPath = root.appendingPathComponent("emptybin", isDirectory: true)
        usesOverride = useOverride
        configRoot = useOverride
            ? root.appendingPathComponent(configDirectoryName, isDirectory: true)
            : home.appendingPathComponent(".codex", isDirectory: true)
        sessionsRoot = configRoot.appendingPathComponent("sessions", isDirectory: true)
        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        try manager.createDirectory(at: isolatedPath, withIntermediateDirectories: true)
    }

    var environment: [String: String] {
        var env = ["PATH": isolatedPath.path]
        if usesOverride {
            env["CODEX_HOME"] = configRoot.path
        }
        return env
    }

    func discovery() -> CodexCLIDiscoveryService {
        CodexCLIDiscoveryService(homeDirectory: home, environment: environment)
    }

    func extractor() -> CodexCLIUsageExtractor {
        CodexCLIUsageExtractor(discovery: discovery())
    }

    func adapter() -> CodexCLIAdapter {
        let discovery = discovery()
        return CodexCLIAdapter(
            discovery: discovery,
            extractor: CodexCLIUsageExtractor(discovery: discovery)
        )
    }

    func createConfigDirectory() throws {
        try FileManager.default.createDirectory(at: configRoot, withIntermediateDirectories: true)
    }

    func createSessionsRoot() throws {
        try FileManager.default.createDirectory(at: sessionsRoot, withIntermediateDirectories: true)
    }

    @discardableResult
    func writeSession(
        datePath: String = "2026/12/18",
        fileName: String = "rollout-test.jsonl",
        lines: [String]
    ) throws -> URL {
        let directory = sessionsRoot.appendingPathComponent(datePath, isDirectory: true)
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

struct CodexCLITestClock {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let t1 = "2026-12-18T10:00:00.000Z"
    static let t2 = "2026-12-18T10:05:00.000Z"
    static let t3 = "2026-12-18T10:10:00.000Z"
}

enum CodexCLIFixtureLines {
    static func json(_ object: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    static func usage(
        input: Int? = 100,
        cached: Int? = 40,
        output: Int? = 30,
        reasoning: Int? = 10
    ) -> [String: Any] {
        var usage: [String: Any] = [:]
        if let input { usage["input_tokens"] = input }
        if let cached { usage["cached_input_tokens"] = cached }
        if let output { usage["output_tokens"] = output }
        if let reasoning { usage["reasoning_output_tokens"] = reasoning }
        return usage
    }

    static func sessionMeta(
        id: String? = "sess-1",
        cwd: String? = "/work/ModelBar",
        model: String? = nil,
        timestamp: String? = CodexCLITestClock.t1
    ) -> String {
        var payload: [String: Any] = [:]
        if let id { payload["id"] = id }
        if let cwd { payload["cwd"] = cwd }
        if let model { payload["model"] = model }
        var root: [String: Any] = ["type": "session_meta", "payload": payload]
        if let timestamp { root["timestamp"] = timestamp }
        return json(root)
    }

    static func turnContext(
        model: String? = "gpt-5-codex",
        timestamp: String? = CodexCLITestClock.t1
    ) -> String {
        var payload: [String: Any] = [:]
        if let model { payload["model"] = model }
        var root: [String: Any] = ["type": "turn_context", "payload": payload]
        if let timestamp { root["timestamp"] = timestamp }
        return json(root)
    }

    static func tokenCount(
        timestamp: String? = CodexCLITestClock.t1,
        total: [String: Any]? = nil,
        last: [String: Any]? = nil,
        info: [String: Any]? = nil
    ) -> String {
        let resolvedInfo: [String: Any]
        if let info {
            resolvedInfo = info
        } else {
            var built: [String: Any] = [:]
            if let total { built["total_token_usage"] = total }
            if let last { built["last_token_usage"] = last }
            resolvedInfo = built
        }
        let payload: [String: Any] = ["type": "token_count", "info": resolvedInfo]
        return eventMsg(timestamp: timestamp, payload: payload)
    }

    static func eventMsg(
        timestamp: String?,
        payload: [String: Any]
    ) -> String {
        var root: [String: Any] = ["type": "event_msg", "payload": payload]
        if let timestamp { root["timestamp"] = timestamp }
        return json(root)
    }
}
