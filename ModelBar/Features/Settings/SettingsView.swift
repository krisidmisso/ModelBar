import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var confirmingResetSampleData = false
    @State private var confirmingDeleteUsage = false

    var body: some View {
        Form {
            Section("Menu Bar") {
                Picker("Display", selection: displayMode) {
                    Text("Cost").tag(MenuBarDisplayMode.cost)
                    Text("Tokens").tag(MenuBarDisplayMode.tokens)
                    Text("Both").tag(MenuBarDisplayMode.both)
                }
                .pickerStyle(.segmented)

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

            Section("Connections") {
                let providers = IntegrationList(integrations: model.integrations).items(for: .provider)
                if providers.isEmpty {
                    Text("No provider integrations available yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(providers) { integration in
                        ConnectionRow(integration: integration)
                    }
                }
                Text("API keys are stored locally in macOS Keychain. Values are never shown after saving.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
    }

    private var displayMode: Binding<MenuBarDisplayMode> {
        Binding(
            get: { model.settings.menuBarDisplayMode },
            set: { value in updateSettings { $0.menuBarDisplayMode = value } }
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

private struct ConnectionRow: View {
    let integration: Integration
    @Environment(AppModel.self) private var model
    @State private var showingEditor = false
    @State private var apiKey = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(integration.displayName)
                    Text(connectionLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if showsCredentialActions {
                    if integration.connectionState == .connected {
                        Button("Replace") { showingEditor = true }
                        Button("Remove", role: .destructive) {
                            Task { await model.deleteCredential(for: integration.id) }
                        }
                    } else {
                        Button("Set API Key") { showingEditor = true }
                    }
                }
            }
        }
        .sheet(isPresented: $showingEditor) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Connect \(integration.displayName)")
                    .font(.headline)
                SecureField("API key", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancel") { showingEditor = false; apiKey = "" }
                    Button("Save") {
                        let value = apiKey
                        apiKey = ""
                        showingEditor = false
                        Task { await model.saveCredential(value, for: integration.id) }
                    }
                    .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 420)
        }
    }

    private var showsCredentialActions: Bool {
        switch integration.connectionState {
        case .connected, .needsAuthentication, .error:
            return true
        case .notConnected, .simulated:
            // No credential requirement / mock-simulated rows.
            return false
        }
    }

    private var connectionLabel: String {
        switch integration.connectionState {
        case .connected: "Connected (API key stored in Keychain)"
        case .needsAuthentication: "Not connected (API key required)"
        case .notConnected: "Not connected"
        case .simulated: "Simulated (Milestone 1)"
        case .error: integration.lastErrorMessage ?? "Connection error"
        }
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
