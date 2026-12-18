import SwiftUI

struct IntegrationsView: View {
    @Environment(AppModel.self) private var model

    private let groups: [IntegrationCategory] = [.provider, .application, .agent]

    var body: some View {
        let list = IntegrationList(integrations: model.integrations)
        NavigationStack {
            Group {
                if model.integrations.isEmpty {
                    ContentUnavailableView {
                        Label("No integrations", systemImage: "square.stack.3d.up")
                    } description: {
                        Text("Integrations will appear here as they are detected or connected.")
                    }
                } else {
                    List {
                        ForEach(groups, id: \.self) { category in
                            let items = list.items(for: category)
                            Section(category.displayName) {
                                if items.isEmpty {
                                    Text("No \(category.displayName.lowercased()) found.")
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(items) { integration in
                                        NavigationLink(value: integration.id) {
                                            IntegrationRow(integration: integration)
                                        }
                                        .accessibilityIdentifier(AccessibilityID.integrationRow(integration.id))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .accessibilityIdentifier(AccessibilityID.section(.integrations))
            .navigationDestination(for: String.self) { integrationID in
                IntegrationDetailView(integrationID: integrationID)
            }
        }
    }
}

private struct IntegrationRow: View {
    let integration: Integration
    @Environment(AppModel.self) private var model
    @State private var showingEditor = false
    @State private var apiKey = ""

    private var presentation: IntegrationPresentation {
        IntegrationPresentation(integration: integration)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: integration.category.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(integration.displayName)
                        .font(.headline)
                    if integration.connectionState == .connected {
                        Label("Connected", systemImage: "key.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(integration.metadata.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                CapabilityBadges(capabilities: integration.capabilities)

                if presentation.showsCredentialActions {
                    credentialActions
                } else if integration.connectionState == .needsAuthentication {
                    Text("API key required to connect.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            IntegrationStatusBadge(status: integration.status)
                .accessibilityIdentifier(AccessibilityID.integrationStatus(integration.id))
        }
        .padding(.vertical, 4)
        .opacity(presentation.opacity)
        .overlay(alignment: .leading) {
            if presentation.showsWarningTint {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.orange.opacity(0.18))
                    .frame(width: 3)
                    .padding(.vertical, 2)
            }
        }
        .sheet(isPresented: $showingEditor) {
            credentialSheet
        }
    }

    @ViewBuilder
    private var credentialActions: some View {
        HStack(spacing: 8) {
            if integration.connectionState == .connected {
                Button("Replace key") { showingEditor = true }
                    .buttonStyle(.borderless)
                Button("Remove key", role: .destructive) {
                    Task { await model.deleteCredential(for: integration.id) }
                }
                .buttonStyle(.borderless)
            } else {
                Button("Set API key") { showingEditor = true }
                    .buttonStyle(.bordered)
            }
        }
        .font(.caption)
        .padding(.top, 2)
    }

    private var credentialSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect \(integration.displayName)")
                .font(.headline)
            SecureField("API key", text: $apiKey)
                .textFieldStyle(.roundedBorder)
            Text("Stored locally in macOS Keychain. Never shown after saving.")
                .font(.caption)
                .foregroundStyle(.secondary)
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

nonisolated struct IntegrationPresentation: Sendable {
    let integration: Integration

    var isWarning: Bool {
        integration.status == .error
            || integration.status == .needsPermission
            || integration.connectionState == .error
            || integration.connectionState == .needsAuthentication
    }

    var isActive: Bool {
        if integration.connectionState == .connected || integration.connectionState == .simulated {
            return true
        }
        switch integration.status {
        case .detected, .supported, .partiallySupported:
            // "detected on system" / working supported integration => active.
            // Unsupported/notDetected are grey.
            return integration.status != .notDetected
        case .notDetected, .unsupported, .needsPermission, .error:
            return false
        }
    }

    var opacity: Double {
        if isWarning { return 1.0 }
        return isActive ? 1.0 : 0.45
    }

    var showsWarningTint: Bool { isWarning }

    var showsCredentialActions: Bool {
        switch integration.connectionState {
        case .connected, .needsAuthentication, .error:
            true
        case .notConnected, .simulated:
            false
        }
    }
}

extension IntegrationCategory {
    var displayName: String {
        switch self {
        case .provider: "Providers"
        case .application: "Applications"
        case .agent: "Agents"
        }
    }

    var systemImage: String {
        switch self {
        case .provider: "cloud"
        case .application: "macwindow"
        case .agent: "cpu"
        }
    }
}
