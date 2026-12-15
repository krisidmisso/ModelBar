import SwiftUI

/// Compact colored badge for an integration's status.
struct IntegrationStatusBadge: View {
    let status: IntegrationStatus

    var body: some View {
        Text(status.displayName)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(status.tint)
            .background(status.tint.opacity(0.14), in: Capsule())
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

extension IntegrationStatus {
    var displayName: String {
        switch self {
        case .notDetected: "Not detected"
        case .detected: "Detected"
        case .supported: "Supported"
        case .partiallySupported: "Partial"
        case .needsPermission: "Needs permission"
        case .unsupported: "Unsupported"
        case .error: "Error"
        }
    }

    var tint: Color {
        switch self {
        case .supported: .green
        case .partiallySupported: .orange
        case .needsPermission: .yellow
        case .detected: .blue
        case .notDetected: .secondary
        case .unsupported: .secondary
        case .error: .red
        }
    }
}
