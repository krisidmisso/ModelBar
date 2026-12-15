import Foundation
import Testing
@testable import ModelBar

nonisolated enum OpenCodeTestError: Error, Sendable {
    case unavailable
}

nonisolated struct OpenCodeProcessStub: OpenCodeProcessRunning {
    let responses: [String: OpenCodeProcessResult]
    let failAll: Bool

    init(responses: [String: OpenCodeProcessResult] = [:], failAll: Bool = false) {
        self.responses = responses
        self.failAll = failAll
    }

    func run(_ arguments: [String]) async throws -> OpenCodeProcessResult {
        if failAll { throw OpenCodeTestError.unavailable }
        return responses[arguments.joined(separator: " ")]
            ?? OpenCodeProcessResult(stdout: "", stderr: "unexpected command", exitCode: 127)
    }
}

nonisolated struct OpenCodeFileStub: OpenCodeFileChecking {
    let existing: Set<String>

    func fileExists(atPath path: String) -> Bool {
        existing.contains(path)
    }
}

@Suite("OpenCodeDiscoveryService")
struct OpenCodeDiscoveryServiceTests {
    private let dataPath = "/Users/test/.local/share/opencode"
    private let dbPath = "/Users/test/.local/share/opencode/opencode.db"

    private func pathsOutput() -> String {
        """
        home       /Users/test
        data       \(dataPath)
        cache      /Users/test/.cache/opencode
        config     /Users/test/.config/opencode
        state      /Users/test/.local/state/opencode
        tmp        /tmp/opencode
        bin        /Users/test/.cache/opencode/bin
        log        \(dataPath)/log
        repos      \(dataPath)/repos
        db         \(dbPath)
        """
    }

    @Test("CLI success reports an operational installation with version and active paths")
    func cliSuccessIsOperational() async {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v2.5.1\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: pathsOutput(), stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(stdout: "http://127.0.0.1:49374\n", stderr: "", exitCode: 0),
            "api get /api/info": OpenCodeProcessResult(
                stdout: "{\"version\":\"2.5.1\",\"pid\":4035}",
                stderr: "",
                exitCode: 0
            ),
        ])
        let service = OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: [dbPath]),
            environment: [:]
        )

        let installation = await service.discover()

        #expect(installation.state == .operational)
        #expect(installation.version == "2.5.1")
        #expect(installation.dataDirectory == dataPath)
        #expect(installation.databasePath == dbPath)
        #expect(installation.limitations.isEmpty)
    }

    @Test("A version outside major 2 is unsupported even when paths are available")
    func unsupportedVersionIsReported() async {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v1.0.0\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: pathsOutput(), stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(stdout: "http://127.0.0.1:49374\n", stderr: "", exitCode: 0),
        ])
        let service = OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: [dbPath]),
            environment: [:]
        )

        let installation = await service.discover()

        #expect(installation.state == .unsupportedVersion)
        #expect(installation.version == "1.0.0")
        #expect(installation.databasePath == dbPath)
    }

    @Test("When the CLI is unavailable the standard database path is used with a limitation")
    func cliUnavailableFallsBack() async {
        let fallbackDB = NSHomeDirectory() + "/.local/share/opencode/opencode.db"
        let service = OpenCodeDiscoveryService(
            runner: OpenCodeProcessStub(failAll: true),
            files: OpenCodeFileStub(existing: [fallbackDB]),
            environment: [:]
        )

        let installation = await service.discover()

        #expect(installation.state == .operational)
        #expect(installation.version == nil)
        #expect(installation.dataDirectory == NSHomeDirectory() + "/.local/share/opencode")
        #expect(installation.databasePath == fallbackDB)
        #expect(installation.limitations.contains("CLI unavailable; paths inferred"))
    }

    @Test("A reachable CLI with an unreachable service stays installed, not operational")
    func serviceUnreachableIsInstalled() async {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v2.5.1\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: pathsOutput(), stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(stdout: "", stderr: "not running", exitCode: 1),
        ])
        let service = OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: [dbPath]),
            environment: [:]
        )

        let installation = await service.discover()

        #expect(installation.state == .installed)
        #expect(installation.limitations.contains("background service unreachable"))
    }

    @Test("No CLI and no known database reports not installed")
    func nothingFoundIsNotInstalled() async {
        let service = OpenCodeDiscoveryService(
            runner: OpenCodeProcessStub(failAll: true),
            files: OpenCodeFileStub(existing: []),
            environment: [:]
        )

        let installation = await service.discover()

        #expect(installation.state == .notInstalled)
        #expect(installation.databasePath == nil)
    }

    @Test("A relative OPENCODE_DB override resolves under the discovered data directory")
    func relativeDatabaseOverride() async {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v2.5.1\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: pathsOutput(), stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(stdout: "http://127.0.0.1:49374\n", stderr: "", exitCode: 0),
        ])
        let service = OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: [dataPath + "/custom.db"]),
            environment: ["OPENCODE_DB": "custom.db"]
        )

        let installation = await service.discover()

        #expect(installation.databasePath == dataPath + "/custom.db")
    }
}
