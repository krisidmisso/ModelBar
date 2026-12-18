import SwiftUI

struct IntegrationsView: View {
    @Environment(AppModel.self) private var model
    @State private var connectionTarget: CredentialConnectionTarget?

    var body: some View {
        let items = IntegrationList(integrations: model.integrations).items(for: .application)
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("No coding agents", systemImage: "terminal")
                    } description: {
                        Text("Coding agents will appear here as they are detected or connected.")
                    }
                } else {
                    List {
                        Section("Coding Agents") {
                            ForEach(items) { integration in
                                actionableRow(for: integration)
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
        .sheet(item: $connectionTarget) { target in
            CredentialEditorSheet(
                integration: target.integration,
                requirement: target.requirement
            )
        }
    }

    @ViewBuilder
    private func actionableRow(for integration: Integration) -> some View {
        let presentation = presentation(for: integration)
        Group {
            switch presentation.action {
            case .openDetails:
                NavigationLink(value: integration.id) {
                    IntegrationRow(integration: integration, presentation: presentation)
                }
            case .connect(let requirement):
                Button {
                    connectionTarget = CredentialConnectionTarget(
                        integration: integration,
                        requirement: requirement
                    )
                } label: {
                    IntegrationRow(integration: integration, presentation: presentation)
                }
                .buttonStyle(.plain)
            case .scan:
                Button {
                    Task { await model.scanIntegration(id: integration.id) }
                } label: {
                    IntegrationRow(integration: integration, presentation: presentation)
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.integrationRow(integration.id))
    }

    private func presentation(for integration: Integration) -> IntegrationPresentation {
        IntegrationPresentation(
            integration: integration,
            credentialRequirement: model.credentialRequirement(for: integration.id),
            scanState: model.scanState(for: integration.id)
        )
    }
}

private struct CredentialConnectionTarget: Identifiable {
    let integration: Integration
    let requirement: CredentialRequirement

    var id: String { integration.id }
}

private struct IntegrationRow: View {
    let integration: Integration
    let presentation: IntegrationPresentation

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "terminal")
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

                if let supportingMessage = presentation.supportingMessage {
                    Text(supportingMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)

            trailingContent
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .overlay(alignment: .leading) {
            if presentation.showsWarningTint {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.orange.opacity(0.18))
                    .frame(width: 3)
                    .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder
    private var trailingContent: some View {
        if presentation.state == .available, presentation.scanState == .scanning {
            HStack(spacing: 4) {
                ProgressView()
                    .controlSize(.small)
                Text("Checking…")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Checking")
            .accessibilityIdentifier(AccessibilityID.integrationAction(integration.id))
        } else if let badge = presentation.badge {
            IntegrationBadge(text: badge.text, tone: badge.tone)
                .accessibilityLabel("Status: \(badge.text)")
                .accessibilityIdentifier(AccessibilityID.integrationStatus(integration.id))
        } else if let actionTitle = presentation.actionTitle {
            HStack(spacing: 4) {
                Text(actionTitle)
                Image(systemName: actionIcon)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tint)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(actionTitle)
            .accessibilityIdentifier(AccessibilityID.integrationAction(integration.id))
        }
    }

    private var actionIcon: String {
        switch presentation.action {
        case .connect: "key.fill"
        case .scan: "arrow.clockwise"
        case .openDetails: "chevron.right"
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
