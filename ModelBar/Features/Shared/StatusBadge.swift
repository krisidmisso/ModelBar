import SwiftUI

/// Compact badge for an integration's user-facing state.
struct IntegrationBadge: View {
    let text: String
    let tone: IntegrationBadgeTone

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(tone.tint)
            .background(tone.tint.opacity(0.14), in: Capsule())
    }
}

/// Compact colored badge for an integration's technical status.
struct IntegrationStatusBadge: View {
    let status: IntegrationStatus

    var body: some View {
        IntegrationBadge(text: status.displayName, tone: status.badgeTone)
            .accessibilityLabel("Status: \(status.displayName)")
    }
}

/// Compact badges for the capabilities an integration declares.
struct CapabilityBadges: View {
    let capabilities: UsageCapabilities

    var body: some View {
        HStack(spacing: 4) {
            if capabilities.supportsActualCost {
                badge("Cost", systemImage: "dollarsign.circle")
            }
            if capabilities.supportsTokenBreakdown {
                badge("Tokens", systemImage: "number")
            }
            if capabilities.supportsLiveUsage {
                badge("Live", systemImage: "bolt")
            }
            if capabilities.supportsHistoricalUsage {
                badge("History", systemImage: "clock")
            }
        }
    }

    private func badge(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(.secondary)
            .background(.quaternary.opacity(0.5), in: Capsule())
    }
}

extension IntegrationBadgeTone {
    var tint: Color {
        switch self {
        case .blue: .blue
        case .orange: .orange
        case .yellow: .yellow
        case .red: .red
        case .neutral: .secondary
        }
    }
}

extension IntegrationStatus {
    var displayName: String {
        switch self {
        case .notDetected: "Not detected"
        case .detected: "Detected"
        case .supported: "Detected"
        case .partiallySupported: "Partial"
        case .needsPermission: "Needs permission"
        case .unsupported: "Unsupported"
        case .error: "Error"
        }
    }

    var badgeTone: IntegrationBadgeTone {
        switch self {
        case .supported, .detected: .blue
        case .partiallySupported: .orange
        case .needsPermission: .yellow
        case .notDetected, .unsupported: .neutral
        case .error: .red
        }
    }
}
