import SwiftUI

/// Compact badge that keeps reported, estimated, and unknown costs distinct.
struct CostTypeBadge: View {
    let costType: CostType

    var body: some View {
        Label(costType.displayName, systemImage: costType.systemImage)
            .labelStyle(.titleAndIcon)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(costType.tint)
            .background(costType.tint.opacity(0.14), in: Capsule())
    }
}

extension CostType {
    var displayName: String {
        switch self {
        case .providerReported: "Reported"
        case .calculated: "Estimated"
        case .unknown: "Unknown"
        }
    }

    var systemImage: String {
        switch self {
        case .providerReported: "checkmark.seal"
        case .calculated: "function"
        case .unknown: "questionmark.circle"
        }
    }

    var tint: Color {
        switch self {
        case .providerReported: .green
        case .calculated: .blue
        case .unknown: .orange
        }
    }
}
