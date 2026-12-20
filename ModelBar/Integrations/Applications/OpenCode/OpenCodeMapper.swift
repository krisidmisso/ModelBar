import Foundation

nonisolated enum OpenCodeExtractionIssueReason: String, Sendable, Equatable {
    case missingSessionID
    case missingTimestamp
    case invalidTokenCount
    case invalidCost
    case missingTokenData
    case unparseableModelMetadata
}

/// A non-sensitive extraction diagnostic. Carries only a reason code and, when
/// known, the source session ID; never raw field values.
nonisolated struct OpenCodeExtractionIssue: Sendable, Equatable {
    let sessionID: String?
    let reason: OpenCodeExtractionIssueReason
}

/// Result of mapping one session. Issues that invalidate the session
/// (missing ID/timestamp, negative tokens) return `record == nil`; issues
/// that keep otherwise-valid usage (bad cost, missing token data,
/// unparseable model) return both.
nonisolated struct OpenCodeMappingOutcome: Sendable, Equatable {
    let record: UsageRecord?
    let issue: OpenCodeExtractionIssue?
}

/// Pure mapping from whitelisted OpenCode session metadata to a normalized,
/// session-level `UsageRecord`. No I/O; timestamps and cost are preserved as
/// reported by OpenCode.
nonisolated struct OpenCodeMapper: Sendable {
    func map(_ session: OpenCodeSessionMetadata, now: Date = Date()) -> OpenCodeMappingOutcome {
        guard !session.sessionID.isEmpty else {
            return OpenCodeMappingOutcome(
                record: nil,
                issue: OpenCodeExtractionIssue(sessionID: nil, reason: .missingSessionID)
            )
        }
        let issueSessionID = session.sessionID

        // Session usage is cumulative and grows while the session is active.
        // Attribute the totals to its latest activity so usage from a session
        // that crosses midnight or a week boundary lands in today/this week.
        guard let timestamp = session.updatedAt ?? session.createdAt else {
            return OpenCodeMappingOutcome(
                record: nil,
                issue: OpenCodeExtractionIssue(sessionID: issueSessionID, reason: .missingTimestamp)
            )
        }

        let tokenCounts = [
            session.inputTokens,
            session.outputTokens,
            session.reasoningTokens,
            session.cacheReadTokens,
            session.cacheWriteTokens,
        ]
        guard tokenCounts.allSatisfy({ $0 >= 0 }) else {
            return OpenCodeMappingOutcome(
                record: nil,
                issue: OpenCodeExtractionIssue(sessionID: issueSessionID, reason: .invalidTokenCount)
            )
        }

        // Cost: mirror the reader's availability, except that a negative
        // reported cost is unusable and degrades to unknown with an issue.
        var issueReason: OpenCodeExtractionIssueReason?
        let costUSD: Decimal?
        let costType: CostType
        if let cost = session.cost, cost < 0 {
            costUSD = nil
            costType = .unknown
            issueReason = .invalidCost
        } else {
            switch session.costAvailability {
            case .reported:
                if let cost = session.cost {
                    costUSD = cost
                    costType = .providerReported
                } else {
                    costUSD = nil
                    costType = .unknown
                    issueReason = .invalidCost
                }
            case .unknown:
                costUSD = nil
                costType = .unknown
                if session.cost != nil || session.hasUnparseableCost {
                    // Reader guarantees unknown implies no amount; flag the
                    // inconsistent defensive case, and unparseable cost text,
                    // instead of dropping either silently.
                    issueReason = .invalidCost
                }
            }
        }

        // Missing token data keeps the record with 0 placeholders, but flags
        // the issue so an invented zero is never persisted silently.
        if issueReason == nil && !session.missingTokenFields.isEmpty {
            issueReason = .missingTokenData
        }

        // Model identity: structured JSON yields id/providerID verbatim;
        // missing model stays nil without an issue. A plain non-JSON value
        // that fails to parse keeps the raw string (legacy identifier), but a
        // JSON-shaped value that fails to parse must never be stored raw: it
        // could carry unknown keys that the parser deliberately ignores.
        // Single-issue outcome precedence:
        // .invalidCost > .missingTokenData > .unparseableModelMetadata.
        var model: String?
        var provider: String?
        if let rawModel = session.model {
            let trimmedModel = rawModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedModel.isEmpty {
                let identity = OpenCodeModelIdentity.parse(rawModel)
                let usableID = identity?.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? identity?.id
                    : nil
                if let identity, let usableID {
                    model = usableID
                    if let providerID = identity.providerID,
                       !providerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        provider = providerID
                    }
                } else if trimmedModel.hasPrefix("{") {
                    model = nil
                    provider = nil
                    if issueReason == nil {
                        issueReason = .unparseableModelMetadata
                    }
                } else {
                    model = rawModel
                    if issueReason == nil {
                        issueReason = .unparseableModelMetadata
                    }
                }
            }
        }

        let record: UsageRecord
        do {
            record = try UsageRecord(
                timestamp: timestamp,
                provider: provider,
                application: "opencode",
                agent: session.agent,
                model: model,
                project: session.projectID,
                sessionID: session.sessionID,
                inputTokens: session.inputTokens,
                outputTokens: session.outputTokens,
                cachedInputTokens: session.cacheReadTokens,
                cacheCreationTokens: session.cacheWriteTokens,
                reasoningTokens: session.reasoningTokens,
                costUSD: costUSD,
                costType: costType,
                source: .localDatabase,
                externalRequestID: nil,
                integrationID: "opencode",
                sourceRecordID: session.sessionID,
                collectedAt: now
            )
        } catch let error as UsageRecordError {
            // Pre-validation above should make this unreachable; convert any
            // domain rejection into an issue instead of dropping silently.
            let reason: OpenCodeExtractionIssueReason
            switch error {
            case .negativeTokenCount:
                return OpenCodeMappingOutcome(
                    record: nil,
                    issue: OpenCodeExtractionIssue(sessionID: issueSessionID, reason: .invalidTokenCount)
                )
            case .unknownCostHasAmount, .pricedCostMissingAmount:
                reason = .invalidCost
            }
            return OpenCodeMappingOutcome(
                record: nil,
                issue: OpenCodeExtractionIssue(sessionID: issueSessionID, reason: reason)
            )
        } catch {
            return OpenCodeMappingOutcome(
                record: nil,
                issue: OpenCodeExtractionIssue(sessionID: issueSessionID, reason: .invalidCost)
            )
        }

        return OpenCodeMappingOutcome(
            record: record,
            issue: issueReason.map { OpenCodeExtractionIssue(sessionID: issueSessionID, reason: $0) }
        )
    }
}
