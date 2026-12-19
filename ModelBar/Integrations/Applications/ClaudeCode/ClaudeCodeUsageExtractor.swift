import Foundation

nonisolated enum ClaudeCodeExtractionError: Error, Equatable, Sendable {
    case sourceUnavailable(String)
    case readFailed(String)
}

/// Parses Claude Code session transcript JSONL into normalized usage records.
/// Only structured usage metadata is read; conversation content is ignored.
nonisolated struct ClaudeCodeUsageExtractor: Sendable {
    private let discovery: ClaudeCodeDiscoveryService

    init(discovery: ClaudeCodeDiscoveryService = ClaudeCodeDiscoveryService()) {
        self.discovery = discovery
    }

    func extract(now: Date = Date()) throws -> LocalUsageExtractionResult {
        let installation = discovery.discover()
        switch installation.state {
        case .notInstalled:
            throw ClaudeCodeExtractionError.sourceUnavailable("Claude Code is not installed.")
        case .permissionDenied:
            throw ClaudeCodeExtractionError.sourceUnavailable(
                installation.limitations.first ?? "Claude Code data directory is not readable."
            )
        case .installedNoUsage:
            return LocalUsageExtractionResult()
        case .operational:
            break
        }

        guard let sessionsRoot = installation.sourceDirectory else {
            throw ClaudeCodeExtractionError.sourceUnavailable("Claude Code is not installed.")
        }

        let files: [URL]
        do {
            files = try LocalUsageFileDiscovery.files(under: sessionsRoot, pathExtension: "jsonl")
        } catch {
            throw ClaudeCodeExtractionError.readFailed(error.localizedDescription)
        }

        var records: [UsageRecord] = []
        var issues: [LocalUsageIssue] = []
        let decoder = JSONDecoder()

        for file in files {
            let fileName = file.lastPathComponent
            let lines: [LocalJSONLLine]
            do {
                lines = try LocalJSONLReader.readNumberedLines(at: file)
            } catch {
                throw ClaudeCodeExtractionError.readFailed("\(fileName): \(error.localizedDescription)")
            }

            let fallbackSessionID = trimmedOrNil(file.deletingPathExtension().lastPathComponent)
            var recordsByKey: [String: UsageRecord] = [:]

            for numberedLine in lines {
                let lineNumber = numberedLine.line
                let data = numberedLine.data
                let line: ClaudeTranscriptLine
                do {
                    line = try decoder.decode(ClaudeTranscriptLine.self, from: data)
                } catch {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .malformedLine)
                    )
                    continue
                }

                guard line.type == "assistant", let usage = line.message?.usage else { continue }

                guard let sessionID = trimmedOrNil(line.sessionId) ?? fallbackSessionID else {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingIdentifier)
                    )
                    continue
                }

                let requestID = trimmedOrNil(line.requestId)
                let messageID = trimmedOrNil(line.message?.id)
                let uuid = trimmedOrNil(line.uuid)
                guard let key = requestID ?? messageID ?? uuid else {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingIdentifier)
                    )
                    continue
                }

                guard let timestampText = trimmedOrNil(line.timestamp),
                      let timestamp = LocalUsageDateParser.parseISO8601(timestampText) else {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTimestamp)
                    )
                    continue
                }

                let tokenValues: [Int64?] = [
                    usage.input_tokens,
                    usage.output_tokens,
                    usage.cache_creation_input_tokens,
                    usage.cache_read_input_tokens,
                ]
                if tokenValues.contains(where: { ($0 ?? 0) < 0 }) {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                    )
                    continue
                }
                if tokenValues.contains(where: { $0 == nil }) {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .missingTokenData)
                    )
                }

                let record: UsageRecord
                do {
                    record = try UsageRecord(
                        timestamp: timestamp,
                        provider: nil,
                        application: "claude-code",
                        agent: nil,
                        model: trimmedOrNil(line.message?.model),
                        project: trimmedOrNil(line.cwd),
                        sessionID: sessionID,
                        inputTokens: usage.input_tokens ?? 0,
                        outputTokens: usage.output_tokens ?? 0,
                        cachedInputTokens: usage.cache_read_input_tokens ?? 0,
                        cacheCreationTokens: usage.cache_creation_input_tokens ?? 0,
                        reasoningTokens: 0,
                        costUSD: nil,
                        costType: .unknown,
                        source: .localFile,
                        externalRequestID: requestID,
                        integrationID: "claude-code",
                        sourceRecordID: "\(sessionID)|\(key)",
                        collectedAt: now
                    )
                } catch {
                    issues.append(
                        LocalUsageIssue(fileName: fileName, line: lineNumber, reason: .invalidTokenCount)
                    )
                    continue
                }

                recordsByKey["\(sessionID)|\(key)"] = record
            }

            records.append(contentsOf: recordsByKey.values)
        }

        records.sort {
            if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
            return ($0.sourceRecordID ?? "") < ($1.sourceRecordID ?? "")
        }
        return LocalUsageExtractionResult(records: records, issues: issues)
    }
}

private nonisolated extension ClaudeCodeUsageExtractor {
    func trimmedOrNil(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}

private nonisolated struct ClaudeTranscriptLine: Decodable {
    struct Message: Decodable {
        struct Usage: Decodable {
            let input_tokens: Int64?
            let output_tokens: Int64?
            let cache_creation_input_tokens: Int64?
            let cache_read_input_tokens: Int64?
        }

        let id: String?
        let model: String?
        let usage: Usage?
    }

    let type: String?
    let uuid: String?
    let sessionId: String?
    let timestamp: String?
    let cwd: String?
    let requestId: String?
    let message: Message?
}
