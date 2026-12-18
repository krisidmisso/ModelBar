import Foundation

nonisolated struct OpenCodeProcessResult: Sendable, Equatable {
    let stdout: String
    let stderr: String
    let exitCode: Int32
}

nonisolated protocol OpenCodeProcessRunning: Sendable {
    func run(_ arguments: [String]) async throws -> OpenCodeProcessResult
}

nonisolated struct SystemOpenCodeProcessRunner: OpenCodeProcessRunning {
    func run(_ arguments: [String]) async throws -> OpenCodeProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["opencode"] + arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        let outputData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return OpenCodeProcessResult(
            stdout: String(decoding: outputData, as: UTF8.self),
            stderr: String(decoding: errorData, as: UTF8.self),
            exitCode: process.terminationStatus
        )
    }
}

nonisolated protocol OpenCodeFileChecking: Sendable {
    func fileExists(atPath path: String) -> Bool
}

nonisolated struct SystemOpenCodeFileChecker: OpenCodeFileChecking {
    func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }
}

nonisolated enum OpenCodeDiscoveryState: String, Sendable, Equatable {
    case notInstalled
    case installed
    case serviceReachable
    case unsupportedVersion
    case operational
}

nonisolated struct OpenCodeInstallation: Sendable, Equatable {
    let state: OpenCodeDiscoveryState
    let version: String?
    let dataDirectory: String?
    let databasePath: String?
    let limitations: [String]
}

nonisolated struct OpenCodeDiscoveryService: Sendable {
    private let runner: any OpenCodeProcessRunning
    private let files: any OpenCodeFileChecking
    private let environment: [String: String]

    init(
        runner: any OpenCodeProcessRunning = SystemOpenCodeProcessRunner(),
        files: any OpenCodeFileChecking = SystemOpenCodeFileChecker(),
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.runner = runner
        self.files = files
        self.environment = environment
    }

    func discover() async -> OpenCodeInstallation {
        var limitations: [String] = []
        var version: String?
        var paths: [String: String] = [:]
        var cliAvailable = false

        if let result = try? await runner.run(["--version"]), result.exitCode == 0 {
            cliAvailable = true
            version = Self.parseVersion(result.stdout)
        }

        if cliAvailable {
            if let result = try? await runner.run(["debug paths"]), result.exitCode == 0 {
                paths = Self.parsePaths(result.stdout)
            } else {
                limitations.append("path discovery failed")
            }
        } else {
            limitations.append("CLI unavailable; paths inferred")
        }

        let home = NSHomeDirectory()
        let dataDirectory = paths["data"] ?? home + "/.local/share/opencode"
        let defaultDatabase = paths["db"] ?? dataDirectory + "/opencode.db"
        let databasePath = Self.resolveDatabasePath(
            override: environment["OPENCODE_DB"],
            dataDirectory: dataDirectory,
            fallback: defaultDatabase
        )

        var serviceReachable = false
        if cliAvailable {
            if let result = try? await runner.run(["service status"]), result.exitCode == 0 {
                serviceReachable = true
                if let info = try? await runner.run(["api get /api/info"]), info.exitCode == 0,
                   let reported = Self.parseAPIVersion(info.stdout) {
                    version = reported
                }
            } else {
                limitations.append("background service unreachable")
            }
        }

        let databaseExists = databasePath.map { files.fileExists(atPath: $0) } ?? false
        let state = Self.resolveState(
            cliAvailable: cliAvailable,
            serviceReachable: serviceReachable,
            databaseExists: databaseExists,
            version: version
        )

        return OpenCodeInstallation(
            state: state,
            version: version,
            dataDirectory: dataDirectory,
            databasePath: state == .notInstalled ? nil : databasePath,
            limitations: limitations
        )
    }

    private static func resolveState(
        cliAvailable: Bool,
        serviceReachable: Bool,
        databaseExists: Bool,
        version: String?
    ) -> OpenCodeDiscoveryState {
        if let version, let major = version.split(separator: ".").first, Int(major) != 2 {
            return .unsupportedVersion
        }
        if !cliAvailable {
            return databaseExists ? .operational : .notInstalled
        }
        if serviceReachable && databaseExists {
            return .operational
        }
        if serviceReachable {
            return .serviceReachable
        }
        return .installed
    }

    private static func resolveDatabasePath(
        override: String?,
        dataDirectory: String,
        fallback: String
    ) -> String? {
        guard let override, !override.isEmpty else { return fallback }
        if override == ":memory:" { return override }
        if override.hasPrefix("/") { return override }
        return dataDirectory + "/" + override
    }

    private static func parseVersion(_ output: String) -> String? {
        for token in output.split(whereSeparator: \.isWhitespace) where token.hasPrefix("v") {
            let candidate = String(token.dropFirst())
            if candidate.contains(".") { return candidate }
        }
        return nil
    }

    private static func parseAPIVersion(_ output: String) -> String? {
        guard let data = output.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["version"] as? String else { return nil }
        return version
    }

    private static func parsePaths(_ output: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            result[String(parts[0])] = String(parts[1]).trimmingCharacters(in: .whitespaces)
        }
        return result
    }
}
