import CoreFoundation
import Foundation

nonisolated enum CodexCLIExtractionError: Error, Equatable, Sendable {
    case sourceUnavailable(String)
    case readFailed(String)
}

/// Parses Codex CLI session rollout JSONL into normalized usage records.
/// Only structured usage metadata is read; conversation content is ignored.
nonisolated struct CodexCLIUsageExtractor: Sendable {
    private let discovery: CodexCLIDiscoveryService

    init(discovery: CodexCLIDiscoveryService = CodexCLIDiscoveryService()) {
        self.discovery = discovery
    }

    func extract(now: Date = Date()) throws -> LocalUsageExtractionResult {
        let installation = discovery.discover()
        switch installation.state {
        case .notInstalled:
            throw CodexCLIExtractionError.sourceUnavailable("Codex CLI is not installed.")
        case .permissionDenied:
            throw CodexCLIExtractionError.sourceUnavailable(
                installation.limitations.first ?? "Codex CLI session directory is not readable."
            )
        case .installedNoUsage:
            return LocalUsageExtractionResult()
        case .operational:
            break
        }

        guard let sessionsRoot = installation.sourceDirectory else {
            throw CodexCLIExtractionError.sourceUnavailable("Codex CLI is not installed.")
        }

        let files: [URL]
        do {
            files = try LocalUsageFileDiscovery.files(under: sessionsRoot, pathExtension: "jsonl")
        } catch {
            throw CodexCLIExtractionError.readFailed(error.localizedDescription)
        }

        var records: [UsageRecord] = []
        var issues: [LocalUsageIssue] = []

        for file in files {
            let fileName = file.lastPathComponent
            let lines: [LocalJSONLLine]
            do {
                lines = try LocalJSONLReader.readNumberedLines(at: file)
            } catch {
                throw CodexCLIExtractionError.readFailed("\(fileName): \(error.localizedDescription)")
            }

            let fallbackSessionID = trimmedNonEmpty(file.deletingPathExtension().lastPathComponent)
            var sessionID: String? = fallbackSessionID
            var project: String?
            var currentModel: String?
            var previousTotal = CodexTokenCounts.zero
            var recordsByID: [String: UsageRecord] = [:]

            for numberedLine in lines {
                let lineNumber = numberedLine.line
                let data = numberedLine.data
                let parsed: Any
                do {
                    parsed = try JSONSerialization.jsonObject(with: data)
                } catch {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .malformedLine)
                    )
                    continue
                }
                guard let root = parsed as? [String: Any],
                      let type = root["type"] as? String else {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .malformedLine)
                    )
                    continue
                }
                let payload = root["payload"] as? [String: Any]

                switch type {
                case "session_meta":
                    if let payload {
                        if let id = trimmedNonEmpty(payload["id"] as? String) {
                            sessionID = id
                        }
                        if let cwd = trimmedNonEmpty(payload["cwd"] as? String) {
                            project = cwd
                        }
                        if let model = trimmedNonEmpty(payload["model"] as? String) {
                            currentModel = model
                        }
                    }
                case "turn_context":
                    if let model = trimmedNonEmpty(payload?["model"] as? String) {
                        currentModel = model
                    }
                case "event_msg":
                    guard let payload,
                          (payload["type"] as? String) == "token_count" else {
                        continue
                    }
                    guard let timestampText = trimmedNonEmpty(root["timestamp"] as? String),
                          let timestamp = LocalUsageDateParser.parseISO8601(timestampText) else {
                        issues.append(
                            LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTimestamp)
                        )
                        continue
                    }
                    guard let resolvedSessionID = trimmedNonEmpty(sessionID ?? fallbackSessionID) else {
                        issues.append(
                            LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingIdentifier)
                        )
                        continue
                    }
                    guard let info = nonNull(payload["info"]) as? [String: Any] else {
                        issues.append(
                            LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTokenData)
                        )
                        continue
                    }

                    if let totalValue = nonNull(info["total_token_usage"]) {
                        guard let total = totalValue as? [String: Any],
                              let current = parseTokenCounts(total) else {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTokenData)
                            )
                            continue
                        }
                        if current.hasNegative {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                            )
                            continue
                        }
                        let delta = current - previousTotal
                        if delta.hasNegative {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                            )
                            continue
                        }
                        if delta.isAllZero {
                            continue
                        }
                        previousTotal = current
                        let sourceRecordID = "\(resolvedSessionID)|total:\(current.input):\(current.cached):\(current.output):\(current.reasoning)"
                        if let record = makeRecord(
                            sessionID: resolvedSessionID,
                            project: project,
                            model: currentModel,
                            tokens: delta,
                            timestamp: timestamp,
                            sourceRecordID: sourceRecordID,
                            now: now
                        ) {
                            recordsByID[sourceRecordID] = record
                        } else {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                            )
                        }
                    } else if let lastValue = nonNull(info["last_token_usage"]) {
                        guard let last = lastValue as? [String: Any],
                              let counts = parseTokenCounts(last) else {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTokenData)
                            )
                            continue
                        }
                        if counts.hasNegative {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                            )
                            continue
                        }
                        let sourceRecordID = "\(resolvedSessionID)|last:\(timestampText):\(counts.input):\(counts.cached):\(counts.output):\(counts.reasoning)"
                        if let record = makeRecord(
                            sessionID: resolvedSessionID,
                            project: project,
                            model: currentModel,
                            tokens: counts,
                            timestamp: timestamp,
                            sourceRecordID: sourceRecordID,
                            now: now
                        ) {
                            recordsByID[sourceRecordID] = record
                        } else {
                            issues.append(
                                LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                            )
                        }
                    } else {
                        issues.append(
                            LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTokenData)
                        )
                        continue
                    }
                default:
                    continue
                }
            }

            records.append(contentsOf: recordsByID.values)
        }

        records.sort {
            if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
            return ($0.sourceRecordID ?? "") < ($1.sourceRecordID ?? "")
        }
        return LocalUsageExtractionResult(records: records, issues: issues)
    }

    private func makeRecord(
        sessionID: String,
        project: String?,
        model: String?,
        tokens: CodexTokenCounts,
        timestamp: Date,
        sourceRecordID: String,
        now: Date
    ) -> UsageRecord? {
        try? UsageRecord(
            timestamp: timestamp,
            provider: nil,
            application: "codex-cli",
            agent: nil,
            model: model,
            project: project,
            sessionID: sessionID,
            inputTokens: tokens.input,
            outputTokens: tokens.output,
            cachedInputTokens: tokens.cached,
            cacheCreationTokens: 0,
            reasoningTokens: tokens.reasoning,
            costUSD: nil,
            costType: .unknown,
            source: .localFile,
            externalRequestID: nil,
            integrationID: "codex-cli",
            sourceRecordID: sourceRecordID,
            collectedAt: now
        )
    }

    private func parseTokenCounts(_ dict: [String: Any]) -> CodexTokenCounts? {
        guard let input = int64Value(dict["input_tokens"]),
              let output = int64Value(dict["output_tokens"]) else {
            return nil
        }
        let cached: Int64
        if let rawCached = nonNull(dict["cached_input_tokens"]) {
            guard let value = int64Value(rawCached) else { return nil }
            cached = value
        } else {
            cached = 0
        }
        let reasoning: Int64
        if let rawReasoning = nonNull(dict["reasoning_output_tokens"]) {
            guard let value = int64Value(rawReasoning) else { return nil }
            reasoning = value
        } else {
            reasoning = 0
        }
        return CodexTokenCounts(input: input, cached: cached, output: output, reasoning: reasoning)
    }

    private func int64Value(_ value: Any?) -> Int64? {
        guard let number = value as? NSNumber else { return nil }
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        let double = number.doubleValue
        guard double.isFinite, double == double.rounded(),
              double >= Double(Int64.min), double <= Double(Int64.max) else {
            return nil
        }
        return number.int64Value
    }

    private func nonNull(_ value: Any?) -> Any? {
        guard let value, !(value is NSNull) else { return nil }
        return value
    }
}

private nonisolated func trimmedNonEmpty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
          !trimmed.isEmpty else {
        return nil
    }
    return trimmed
}

private nonisolated struct CodexTokenCounts: Equatable {
    let input: Int64
    let cached: Int64
    let output: Int64
    let reasoning: Int64

    static let zero = CodexTokenCounts(input: 0, cached: 0, output: 0, reasoning: 0)

    var hasNegative: Bool {
        input < 0 || cached < 0 || output < 0 || reasoning < 0
    }

    var isAllZero: Bool {
        input == 0 && cached == 0 && output == 0 && reasoning == 0
    }

    static func - (lhs: CodexTokenCounts, rhs: CodexTokenCounts) -> CodexTokenCounts {
        CodexTokenCounts(
            input: lhs.input - rhs.input,
            cached: lhs.cached - rhs.cached,
            output: lhs.output - rhs.output,
            reasoning: lhs.reasoning - rhs.reasoning
        )
    }
}
