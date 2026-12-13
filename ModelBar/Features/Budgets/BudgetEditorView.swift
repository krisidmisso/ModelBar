import SwiftUI

/// Adds or edits a single spending limit.
struct BudgetEditorView: View {
    let existing: Budget?

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var period: BudgetPeriod
    @State private var providerID: String?
    @State private var limitText: String
    @State private var errorMessage: String?

    init(budget: Budget?) {
        existing = budget
        _period = State(initialValue: budget?.period ?? .monthly)
        _providerID = State(initialValue: budget?.providerID)
        _limitText = State(
            initialValue: budget.map { DecimalText.string($0.limitUSD) } ?? ""
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(existing == nil ? "Add Budget" : "Edit Budget")
                .font(.title3.weight(.semibold))

            Form {
                Picker("Period", selection: $period) {
                    ForEach(BudgetPeriod.allCases, id: \.self) { period in
                        Text(period.displayName).tag(period)
                    }
                }

                Picker("Applies to", selection: $providerID) {
                    Text("All providers").tag(String?.none)
                    ForEach(providers) { provider in
                        Text(provider.displayName).tag(Optional(provider.id))
                    }
                }

                TextField("Limit (USD)", text: $limitText)
                    .monospacedDigit()
            }
            .formStyle(.grouped)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(parsedLimit == nil)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private var providers: [Integration] {
        IntegrationList(integrations: model.integrations).items(for: .provider)
    }

    private var parsedLimit: Decimal? {
        let trimmed = limitText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX")),
              value > 0
        else {
            return nil
        }
        return value
    }

    private func save() {
        guard let limit = parsedLimit else {
            errorMessage = "Enter a positive USD amount."
            return
        }
        guard let budget = try? Budget(
            id: existing?.id ?? UUID(),
            period: period,
            providerID: providerID,
            limitUSD: limit
        ) else {
            errorMessage = "Enter a positive USD amount."
            return
        }
        Task {
            await model.saveBudget(budget)
            dismiss()
        }
    }
}
