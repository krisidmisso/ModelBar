import SwiftUI

struct IntegrationDetailView: View {
    let integrationID: String

    @Environment(AppModel.self) private var model
    @State private var showingCredentialSheet = false

    var body: some View {
        Group {
            if let integration = model.integrations.first(where: { $0.id == integrationID }) {
                content(for: integration)
            } else {
                ContentUnavailableView(
                    "Integration not found",
                    systemImage: "questionmark.square.dashed",
                    description: Text("This integration is no longer available.")
                )
            }
        }
        .navigationTitle(model.integrations.first(where: { $0.id == integrationID })?.displayName ?? "Integration")
    }

    @ViewBuilder
    private func content(for integration: Integration) -> some View {
        let records = model.usageRecords.filter { $0.integrationID == integration.id }
        let total = IntegrationDetailSummary(records: records)

        List {
            Section("Status") {
                LabeledContent("Integration") { Text(integration.displayName) }
                LabeledContent("Type") { Text(categoryLabel(for: integration)) }
                LabeledContent("Status") { IntegrationStatusBadge(status: integration.status) }
                LabeledContent("Connection") { Text(connectionLabel(for: integration)) }
                if let sourceLocation = integration.metadata.sourceLocation {
                    LabeledContent("Database location") {
                        Text(sourceLocation)
                            .textSelection(.enabled)
                    }
                }
                if let sourceVersion = integration.metadata.sourceVersion {
                    LabeledContent("Version") { Text(sourceVersion) }
                }
                LabeledContent("Last successful synchronization") {
                    Text(formatted(integration.metadata.lastSuccessfulSyncAt))
                }
                LabeledContent("Last discovered") {
                    Text(formatted(integration.lastDiscoveredAt))
                }
                LabeledContent("Last refresh") {
                    Text(formatted(model.lastRefreshDate))
                }
                if let error = integration.lastErrorMessage, !error.isEmpty {
                    LabeledContent("Last error") { Text(error).foregroundStyle(.red) }
                }
            }

            if let requirement = model.credentialRequirement(for: integration.id) {
                Section("Connection") {
                    if integration.connectionState == .connected {
                        Button("Replace \(requirement.label)") {
                            showingCredentialSheet = true
                        }
                        Button("Remove \(requirement.label)", role: .destructive) {
                            Task {
                                await model.deleteCredential(
                                    for: integration.id,
                                    kind: requirement.kind
                                )
                            }
                        }
                    } else {
                        Button("Connect…") {
                            showingCredentialSheet = true
                        }
                    }
                }
            }

            Section("Usage") {
                if records.isEmpty {
                    Text("No usage imported for this integration yet.")
                        .foregroundStyle(.secondary)
                } else {
                    LabeledContent("Total tokens") { Text(total.formattedTokens) }
                    LabeledContent("Input tokens") { Text(formattedTokens(total.inputTokens)) }
                    LabeledContent("Output tokens") { Text(formattedTokens(total.outputTokens)) }
                    LabeledContent("Cached tokens") { Text(formattedTokens(total.cachedTokens)) }
                    LabeledContent("Total recorded cost (known)") { Text(total.formattedCost) }
                    LabeledContent("Unknown cost records") { Text("\(total.unknownCount)") }
                    LabeledContent("Records") { Text("\(total.recordCount)") }
                    LabeledContent("Sessions") { Text("\(total.sessionCount)") }
                    LabeledContent("Projects") { Text("\(total.projectCount)") }
                    LabeledContent("Cost type (provider/calculated/unknown)") {
                        Text("\(total.providerReportedCount) / \(total.calculatedCount) / \(total.unknownCount)")
                    }
                }
            }

            if !records.isEmpty {
                breakdownSection(title: "By model", rows: grouped(records) { $0.model ?? "(unknown model)" })
                breakdownSection(title: "By project", rows: grouped(records) { $0.project ?? "(no project)" })
                breakdownSection(title: "By day", rows: groupedByDay(records))
                breakdownSection(title: "By session", rows: grouped(records) { $0.sessionID ?? $0.sourceRecordID ?? $0.id.uuidString })
            }

            Section("Data information") {
                LabeledContent("Source database") {
                    Text(integration.metadata.sourceLocation ?? integration.metadata.dataSources.joined(separator: ", ").ifEmpty("Unknown"))
                }
                if !integration.metadata.dataSources.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Data sources").font(.subheadline.weight(.medium))
                        ForEach(integration.metadata.dataSources, id: \.self) { item in
                            Text("• \(item)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Capabilities").font(.subheadline.weight(.medium))
                    CapabilityBadges(capabilities: integration.capabilities)
                }
                if !integration.metadata.limitations.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Limitations and unsupported fields").font(.subheadline.weight(.medium))
                        ForEach(integration.metadata.limitations, id: \.self) { item in
                            Text("• \(item)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let error = integration.lastErrorMessage, !error.isEmpty {
                    LabeledContent("Synchronization error") {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }
        }
        .sheet(isPresented: $showingCredentialSheet) {
            if let requirement = model.credentialRequirement(for: integration.id) {
                CredentialEditorSheet(integration: integration, requirement: requirement)
            }
        }
    }

    private func categoryLabel(for integration: Integration) -> String {
        if integration.category == .application && integration.subcategory == .developerTool {
            return "Coding Agent"
        }
        return integration.category.displayName
    }

    private func connectionLabel(for integration: Integration) -> String {
        switch integration.connectionState {
        case .connected: "Connected"
        case .needsAuthentication: "Needs authentication"
        case .notConnected: "Not connected"
        case .simulated: "Simulated"
        case .error: "Error"
        }
    }

    private func formatted(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? "Never"
    }

    private func formattedTokens(_ value: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private func grouped(_ records: [UsageRecord], key: (UsageRecord) -> String) -> [(String, IntegrationDetailSummary)] {
        let groups = Dictionary(grouping: records, by: key)
        return groups.map { name, items in (name, IntegrationDetailSummary(records: items)) }
            .sorted { lhs, rhs in
                if lhs.1.knownCostUSD == rhs.1.knownCostUSD { return lhs.0 < rhs.0 }
                return lhs.1.knownCostUSD > rhs.1.knownCostUSD
            }
    }

    private func groupedByDay(_ records: [UsageRecord]) -> [(String, IntegrationDetailSummary)] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return grouped(records) { formatter.string(from: $0.timestamp) }
    }

    @ViewBuilder
    private func breakdownSection(title: String, rows: [(String, IntegrationDetailSummary)]) -> some View {
        Section(title) {
            ForEach(rows.prefix(20), id: \.0) { name, summary in
                HStack {
                    Text(name).lineLimit(1)
                    Spacer()
                    Text(summary.formattedCost).foregroundStyle(.secondary)
                    Text("•").foregroundStyle(.tertiary)
                    Text(summary.formattedTokens).foregroundStyle(.secondary)
                }
                .font(.callout)
            }
        }
    }
}

nonisolated struct IntegrationDetailSummary: Equatable, Sendable {
    let recordCount: Int
    let inputTokens: Int64
    let outputTokens: Int64
    let cachedTokens: Int64
    let totalTokens: Int64
    let knownCostUSD: Decimal
    let providerReportedCount: Int
    let calculatedCount: Int
    let unknownCount: Int
    let sessionCount: Int
    let projectCount: Int

    init(records: [UsageRecord]) {
        recordCount = records.count
        inputTokens = records.reduce(Int64(0)) { $0 + $1.inputTokens }
        outputTokens = records.reduce(Int64(0)) { $0 + $1.outputTokens }
        cachedTokens = records.reduce(Int64(0)) { $0 + $1.cachedInputTokens + $1.cacheCreationTokens }
        totalTokens = inputTokens + outputTokens
        knownCostUSD = records.compactMap(\.costUSD).reduce(Decimal.zero, +)
        providerReportedCount = records.filter { $0.costType == .providerReported }.count
        calculatedCount = records.filter { $0.costType == .calculated }.count
        unknownCount = records.filter { $0.costType == .unknown }.count
        sessionCount = Set(records.map { $0.sessionID ?? $0.sourceRecordID ?? $0.id.uuidString }).count
        projectCount = Set(records.compactMap(\.project)).count
    }

    var formattedCost: String {
        let number = NSDecimalNumber(decimal: knownCostUSD)
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.maximumFractionDigits = 4
        return formatter.string(from: number) ?? "$\(knownCostUSD)"
    }

    var formattedTokens: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return (formatter.string(from: NSNumber(value: totalTokens)) ?? "\(totalTokens)") + " tok"
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}
