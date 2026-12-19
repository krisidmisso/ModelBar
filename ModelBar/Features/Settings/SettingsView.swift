import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var confirmingResetSampleData = false
    @State private var confirmingDeleteUsage = false
    @State private var diagnosticsPreviewReport = ""
    @State private var diagnosticsPreviewFileName = ""
    @State private var showingDiagnosticsPreview = false

    var body: some View {
        Form {
            Section("Refresh") {
                Picker("Refresh interval", selection: refreshInterval) {
                    ForEach(RefreshInterval.allCases, id: \.self) { interval in
                        Text(interval.displayName).tag(interval)
                    }
                }
                .disabled(!model.settings.automaticDiscoveryEnabled)
            }

            Section("Discovery") {
                Toggle("Automatic discovery", isOn: automaticDiscovery)
            }

            Section("Appearance") {
                Picker("Appearance", selection: appearance) {
                    Text("System").tag(AppearanceMode.system)
                    Text("Light").tag(AppearanceMode.light)
                    Text("Dark").tag(AppearanceMode.dark)
                }
            }

            Section("Currency") {
                LabeledContent("Currency", value: "USD — fixed for Milestone 1")
            }

            Section("Data") {
                Button(model.isRefreshing ? "Refreshing…" : "Refresh Now") {
                    Task { await model.refresh() }
                }
                .disabled(model.isRefreshing)
                .accessibilityIdentifier(AccessibilityID.settingsRefreshNow)

                if let lastRefresh = model.lastRefreshDate {
                    LabeledContent(
                        "Last refresh",
                        value: lastRefresh.formatted(date: .abbreviated, time: .shortened)
                    )
                }

                LabeledContent("Usage records", value: "\(model.usageRecords.count)")
                    .accessibilityIdentifier(AccessibilityID.settingsUsageCount)

                Button("Reset Sample Data") {
                    confirmingResetSampleData = true
                }

                Button("Delete All Usage", role: .destructive) {
                    confirmingDeleteUsage = true
                }
            }

            Section("Diagnostics") {
                Toggle("Save diagnostic log on this Mac", isOn: diagnosticLogEnabled)
                    .accessibilityIdentifier(AccessibilityID.settingsDiagnosticsToggle)

                Text(
                    "Stored only on this Mac. Never includes transcripts, credentials, usage records, or full file paths. Reports are shared only when you export them."
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                Button("Export Diagnostics…") {
                    let now = Date()
                    diagnosticsPreviewReport = model.diagnosticsReport(generatedAt: now)
                    diagnosticsPreviewFileName = DiagnosticsReportBuilder.fileName(for: now)
                    showingDiagnosticsPreview = true
                }
                .accessibilityIdentifier(AccessibilityID.settingsDiagnosticsExport)

                Button("Clear Diagnostic Log") {
                    model.clearDiagnosticLog()
                }
                .accessibilityIdentifier(AccessibilityID.settingsDiagnosticsClear)
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(maxWidth: 640)
        .accessibilityIdentifier(AccessibilityID.section(.settings))
        .alert("Reset sample data?", isPresented: $confirmingResetSampleData) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                Task { await model.resetSampleData() }
            }
        } message: {
            Text("Deletes the sample usage and replaces it with a fresh set. Your budgets and settings stay.")
        }
        .alert("Delete all usage data?", isPresented: $confirmingDeleteUsage) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task { await model.deleteAllUsage() }
            }
        } message: {
            Text("Removes every usage record. Budgets and settings are kept, and deleted data will not be reseeded.")
        }
        .sheet(isPresented: $showingDiagnosticsPreview) {
            DiagnosticsPreviewSheet(
                report: diagnosticsPreviewReport,
                fileName: diagnosticsPreviewFileName
            )
        }
    }

    private var diagnosticLogEnabled: Binding<Bool> {
        Binding(
            get: { model.settings.diagnosticLogEnabled },
            set: { value in
                Task { await model.setDiagnosticLoggingEnabled(value) }
            }
        )
    }

    private var refreshInterval: Binding<RefreshInterval> {
        Binding(
            get: { model.settings.refreshInterval },
            set: { value in updateSettings { $0.refreshInterval = value } }
        )
    }

    private var automaticDiscovery: Binding<Bool> {
        Binding(
            get: { model.settings.automaticDiscoveryEnabled },
            set: { value in updateSettings { $0.automaticDiscoveryEnabled = value } }
        )
    }

    private var appearance: Binding<AppearanceMode> {
        Binding(
            get: { model.settings.appearance },
            set: { value in updateSettings { $0.appearance = value } }
        )
    }

    private func updateSettings(_ change: (inout AppSettings) -> Void) {
        var settings = model.settings
        change(&settings)
        Task { await model.updateSettings(settings) }
    }
}


extension RefreshInterval {
    var displayName: String {
        switch self {
        case .oneMinute: "1 minute"
        case .fiveMinutes: "5 minutes"
        case .fifteenMinutes: "15 minutes"
        case .thirtyMinutes: "30 minutes"
        case .oneHour: "1 hour"
        }
    }
}
