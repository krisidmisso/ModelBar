import Foundation

/// Formats the compact text shown in the menu bar.
nonisolated enum MenuBarLabelFormatter {

    /// USD cost with the locale's currency formatting.
    static func cost(_ amount: Decimal, locale: Locale = .current) -> String {
        amount.formatted(.currency(code: "USD").locale(locale))
    }

    /// Compact token count: `999`, `1K`, `1.5K`, `1.3M`, `1B`.
    static func tokens(_ count: Int64) -> String {
        guard count > 0 else { return "0" }

        let units: [(value: Double, suffix: String)] = [
            (1, ""),
            (1_000, "K"),
            (1_000_000, "M"),
            (1_000_000_000, "B"),
        ]

        var unitIndex = 0
        for (index, unit) in units.enumerated() where Double(count) >= unit.value {
            unitIndex = index
        }

        var rounded = roundedTenths(Double(count) / units[unitIndex].value)
        if rounded >= 1_000, unitIndex + 1 < units.count {
            unitIndex += 1
            rounded = roundedTenths(Double(count) / units[unitIndex].value)
        }

        return compactString(rounded) + units[unitIndex].suffix
    }

    static func label(
        summary: UsageSummary,
        displayMode: MenuBarDisplayMode,
        locale: Locale = .current
    ) -> String {
        switch displayMode {
        case .cost:
            return cost(summary.knownCostUSD, locale: locale)
        case .tokens:
            return tokens(summary.displayedTokenCount)
        case .both:
            return "\(cost(summary.knownCostUSD, locale: locale)) · \(tokens(summary.displayedTokenCount))"
        }
    }

    private static func roundedTenths(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    private static func compactString(_ value: Double) -> String {
        if value == value.rounded() {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }
}
