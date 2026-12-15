import Foundation
import Testing
@testable import ModelBar

@Suite("MenuBarLabelFormatter")
struct MenuBarLabelFormatterTests {

    private let enUS = Locale(identifier: "en_US")

    @Test("Formats USD costs", arguments: [
        (Decimal(string: "0")!, "$0.00"),
        (Decimal(string: "1.23")!, "$1.23"),
        (Decimal(string: "1234.5")!, "$1,234.50"),
    ])
    func formatsCost(_ amount: Decimal, _ expected: String) {
        #expect(MenuBarLabelFormatter.cost(amount, locale: enUS) == expected)
    }

    @Test("Formats token counts compactly", arguments: [
        (Int64(0), "0"),
        (Int64(999), "999"),
        (Int64(1_000), "1K"),
        (Int64(1_500), "1.5K"),
        (Int64(999_999), "1M"),
        (Int64(1_250_000), "1.3M"),
        (Int64(1_000_000_000), "1B"),
    ])
    func formatsTokens(_ count: Int64, _ expected: String) {
        #expect(MenuBarLabelFormatter.tokens(count) == expected)
    }

    @Test("Cost mode uses known spend")
    func costMode() {
        let summary = makeSummary(cost: Decimal(string: "1.23")!, input: 1_000, output: 500)

        let label = MenuBarLabelFormatter.label(
            summary: summary,
            displayMode: .cost,
            locale: enUS
        )

        #expect(label == "$1.23")
    }

    @Test("Token mode shows input plus output tokens")
    func tokenMode() {
        let summary = makeSummary(cost: Decimal(string: "1.23")!, input: 1_000, output: 500)

        let label = MenuBarLabelFormatter.label(
            summary: summary,
            displayMode: .tokens,
            locale: enUS
        )

        #expect(label == "1.5K")
    }

    @Test("Both mode joins cost and tokens")
    func bothMode() {
        let summary = makeSummary(cost: Decimal(string: "1.23")!, input: 1_000, output: 500)

        let label = MenuBarLabelFormatter.label(
            summary: summary,
            displayMode: .both,
            locale: enUS
        )

        #expect(label == "$1.23 · 1.5K")
    }

    private func makeSummary(
        cost: Decimal,
        input: Int64 = 0,
        output: Int64 = 0
    ) -> UsageSummary {
        try! UsageSummary(
            recordCount: 1,
            inputTokens: input,
            outputTokens: output,
            knownCostUSD: cost
        )
    }
}
