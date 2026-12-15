import Foundation

/// User-selected filters for the usage history screen. All filters combine.
nonisolated struct UsageFilter: Equatable, Hashable, Sendable {
    var searchText: String
    var startDate: Date?
    var endDate: Date?
    var providerID: String?
    var applicationID: String?
    var agentID: String?
    var model: String?
    var project: String?
    var costType: CostType?

    init(
        searchText: String = "",
        startDate: Date? = nil,
        endDate: Date? = nil,
        providerID: String? = nil,
        applicationID: String? = nil,
        agentID: String? = nil,
        model: String? = nil,
        project: String? = nil,
        costType: CostType? = nil
    ) {
        self.searchText = searchText
        self.startDate = startDate
        self.endDate = endDate
        self.providerID = providerID
        self.applicationID = applicationID
        self.agentID = agentID
        self.model = model
        self.project = project
        self.costType = costType
    }

    var isActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || startDate != nil
            || endDate != nil
            || providerID != nil
            || applicationID != nil
            || agentID != nil
            || model != nil
            || project != nil
            || costType != nil
    }
}

nonisolated struct FilterOption: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
}

/// Filter values currently present in the recorded usage.
nonisolated struct HistoryFilterOptions: Sendable {
    let providers: [FilterOption]
    let applications: [FilterOption]
    let agents: [FilterOption]
    let models: [String]
    let projects: [String]

    init(records: [UsageRecord], integrations: [Integration]) {
        let list = IntegrationList(integrations: integrations)
        providers = Self.options(records.compactMap(\.provider), list: list)
        applications = Self.options(records.compactMap(\.application), list: list)
        agents = Self.options(records.compactMap(\.agent), list: list)
        models = Set(records.compactMap(\.model)).sorted()
        projects = Set(records.compactMap(\.project)).sorted()
    }

    private static func options(
        _ identifiers: [String],
        list: IntegrationList
    ) -> [FilterOption] {
        Set(identifiers)
            .map { FilterOption(id: $0, label: list.displayName(for: $0)) }
            .sorted { lhs, rhs in
                if lhs.label != rhs.label {
                    return lhs.label < rhs.label
                }
                return lhs.id < rhs.id
            }
    }
}

/// Filters, searches, and orders persisted usage records for display.
///
/// History intentionally shows confirmed duplicates: the records are preserved
/// for auditing even though summaries exclude the duplicate.
nonisolated struct HistoryViewModel: Sendable {
    let records: [UsageRecord]
    let integrations: IntegrationList
    let filter: UsageFilter

    init(records: [UsageRecord], integrations: [Integration], filter: UsageFilter) {
        let list = IntegrationList(integrations: integrations)
        self.integrations = list
        self.filter = filter
        self.records = records
            .filter { Self.matches($0, filter: filter, list: list) }
            .sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp {
                    return lhs.timestamp > rhs.timestamp
                }
                return lhs.id.uuidString > rhs.id.uuidString
            }
    }

    /// Summary of the visible rows, including duplicates.
    func summary() throws -> UsageSummary {
        try UsageAggregationService().summarize(records, excludingDuplicates: false)
    }

    private static func matches(
        _ record: UsageRecord,
        filter: UsageFilter,
        list: IntegrationList
    ) -> Bool {
        if let start = filter.startDate, record.timestamp < start { return false }
        if let end = filter.endDate, record.timestamp > end { return false }
        if let provider = filter.providerID, record.provider != provider { return false }
        if let application = filter.applicationID, record.application != application { return false }
        if let agent = filter.agentID, record.agent != agent { return false }
        if let model = filter.model, record.model != model { return false }
        if let project = filter.project, record.project != project { return false }
        if let costType = filter.costType, record.costType != costType { return false }

        let search = filter.searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !search.isEmpty else { return true }

        let haystack = [
            record.model,
            record.project,
            record.sessionID,
            record.externalRequestID,
            record.provider,
            record.application,
            record.agent,
            record.provider.map(list.displayName(for:)),
            record.application.map(list.displayName(for:)),
            record.agent.map(list.displayName(for:)),
            record.source.rawValue,
            record.costType.rawValue,
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        .lowercased()

        return haystack.contains(search)
    }
}
