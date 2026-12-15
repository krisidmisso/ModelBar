import Foundation

/// How sure ModelBar is that two records describe the same request.
nonisolated enum DuplicateConfidence: String, Codable, Hashable, Sendable {
    /// A shared external request identifier proves the records are the same.
    case confirmed
    /// Matching model, tokens, and timestamp suggest the same request, but no
    /// shared identifier proves it.
    case potential
}

/// One pair of records that may describe the same request.
nonisolated struct DuplicateCandidate: Identifiable, Hashable, Sendable {
    var id: String { "\(primaryID.uuidString)|\(duplicateID.uuidString)" }

    /// The record kept in summaries.
    let primaryID: UUID
    /// The record excluded from summaries while it is flagged.
    let duplicateID: UUID
    let confidence: DuplicateConfidence
}

/// Records with reconciliation metadata applied, plus the pairs that were found.
nonisolated struct ReconciliationReport: Hashable, Sendable {
    let records: [UsageRecord]
    let candidates: [DuplicateCandidate]
}

/// Detects usage that multiple integrations report for the same request.
///
/// Cross-source duplicates are preserved rather than deleted: the raw records
/// stay auditable, while reconciliation status keeps confirmed duplicates out
/// of default summaries. Provider-reported records are preferred as the primary
/// because their cost is authoritative.
nonisolated struct ReconciliationService: Sendable {
    /// Records must share an identifier or describe the same request this close
    /// in time to be considered duplicates.
    private static let potentialMatchInterval: TimeInterval = 1

    init() {}

    func reconcile(_ records: [UsageRecord]) -> ReconciliationReport {
        let pairs = candidatePairs(in: records)
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.confidence != rhs.element.confidence {
                    return lhs.element.confidence == .confirmed
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)

        var used = Set<Int>()
        var updates: [Int: (status: ReconciliationStatus, partnerID: UUID)] = [:]
        var candidates: [DuplicateCandidate] = []

        for pair in pairs {
            guard !used.contains(pair.first), !used.contains(pair.second) else {
                continue
            }
            used.insert(pair.first)
            used.insert(pair.second)

            let primaryIndex = preferredPrimary(between: pair.first, and: pair.second, in: records)
            let duplicateIndex = primaryIndex == pair.first ? pair.second : pair.first
            let primary = records[primaryIndex]
            let duplicate = records[duplicateIndex]

            updates[primaryIndex] = (.matched, duplicate.id)
            updates[duplicateIndex] = (
                pair.confidence == .confirmed ? .confirmedDuplicate : .potentialDuplicate,
                primary.id
            )
            candidates.append(
                DuplicateCandidate(
                    primaryID: primary.id,
                    duplicateID: duplicate.id,
                    confidence: pair.confidence
                )
            )
        }

        let reconciled = records.enumerated().map { index, record -> UsageRecord in
            guard let update = updates[index] else { return record }
            return Self.withReconciliation(record, status: update.status, partnerID: update.partnerID)
        }

        return ReconciliationReport(records: reconciled, candidates: candidates)
    }

    // MARK: - Pairing

    private struct Pair {
        let first: Int
        let second: Int
        let confidence: DuplicateConfidence
    }

    private func candidatePairs(in records: [UsageRecord]) -> [Pair] {
        var pairs: [Pair] = []
        guard records.count > 1 else { return pairs }

        for first in records.indices {
            for second in records.index(after: first)..<records.endIndex {
                let lhs = records[first]
                let rhs = records[second]
                guard lhs.integrationID != rhs.integrationID else { continue }
                guard let confidence = confidence(between: lhs, and: rhs) else { continue }
                pairs.append(Pair(first: first, second: second, confidence: confidence))
            }
        }
        return pairs
    }

    private func confidence(between lhs: UsageRecord, and rhs: UsageRecord) -> DuplicateConfidence? {
        let lhsRequest = nonEmpty(lhs.externalRequestID)
        let rhsRequest = nonEmpty(rhs.externalRequestID)

        if let lhsRequest, let rhsRequest {
            // Two different request identifiers prove these are different
            // requests, even when everything else happens to line up.
            return lhsRequest == rhsRequest ? .confirmed : nil
        }

        guard let lhsModel = lhs.model, lhsModel == rhs.model else { return nil }
        guard lhs.inputTokens == rhs.inputTokens,
              lhs.outputTokens == rhs.outputTokens,
              lhs.cachedInputTokens == rhs.cachedInputTokens,
              lhs.cacheCreationTokens == rhs.cacheCreationTokens,
              lhs.reasoningTokens == rhs.reasoningTokens
        else {
            return nil
        }
        guard abs(lhs.timestamp.timeIntervalSince(rhs.timestamp)) <= Self.potentialMatchInterval else {
            return nil
        }
        return .potential
    }

    // MARK: - Primary selection

    private func preferredPrimary(
        between first: Int,
        and second: Int,
        in records: [UsageRecord]
    ) -> Int {
        let lhs = records[first]
        let rhs = records[second]

        let lhsRank = preferenceRank(lhs)
        let rhsRank = preferenceRank(rhs)
        if lhsRank != rhsRank {
            return lhsRank > rhsRank ? first : second
        }

        let lhsCategory = categoryRank(lhs)
        let rhsCategory = categoryRank(rhs)
        if lhsCategory != rhsCategory {
            return lhsCategory > rhsCategory ? first : second
        }

        if lhs.timestamp != rhs.timestamp {
            return lhs.timestamp < rhs.timestamp ? first : second
        }
        return lhs.id.uuidString < rhs.id.uuidString ? first : second
    }

    private func preferenceRank(_ record: UsageRecord) -> Int {
        switch record.costType {
        case .providerReported: return 2
        case .calculated: return 1
        case .unknown: return 0
        }
    }

    private func categoryRank(_ record: UsageRecord) -> Int {
        if record.provider != nil { return 2 }
        if record.application != nil { return 1 }
        if record.agent != nil { return 1 }
        return 0
    }

    // MARK: - Helpers

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func withReconciliation(
        _ record: UsageRecord,
        status: ReconciliationStatus,
        partnerID: UUID
    ) -> UsageRecord {
        // Only reconciliation metadata changes; the record already passed
        // validation, so rebuilding cannot fail.
        try! UsageRecord(
            id: record.id,
            timestamp: record.timestamp,
            provider: record.provider,
            application: record.application,
            agent: record.agent,
            model: record.model,
            project: record.project,
            sessionID: record.sessionID,
            inputTokens: record.inputTokens,
            outputTokens: record.outputTokens,
            cachedInputTokens: record.cachedInputTokens,
            cacheCreationTokens: record.cacheCreationTokens,
            reasoningTokens: record.reasoningTokens,
            costUSD: record.costUSD,
            costType: record.costType,
            source: record.source,
            externalRequestID: record.externalRequestID,
            integrationID: record.integrationID,
            sourceRecordID: record.sourceRecordID,
            collectedAt: record.collectedAt,
            reconciliationStatus: status,
            reconciledWithID: partnerID,
            currencyCode: record.currencyCode,
            pricingRuleID: record.pricingRuleID,
            pricingEffectiveDate: record.pricingEffectiveDate
        )
    }
}
