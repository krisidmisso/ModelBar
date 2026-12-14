import SwiftUI

struct BudgetsView: View {
    @Environment(AppModel.self) private var model

    @State private var editorTarget: BudgetEditorTarget?
    @State private var budgetPendingDeletion: Budget?

    private var progress: [BudgetProgress] {
        (try? BudgetService().progress(
            for: model.budgets,
            records: model.usageRecords,
            now: Date(),
            calendar: .current
        )) ?? []
    }

    private var integrations: IntegrationList {
        IntegrationList(integrations: model.integrations)
    }

    var body: some View {
        Group {
            if progress.isEmpty {
                ContentUnavailableView {
                    Label("No budgets yet", systemImage: "target")
                } description: {
                    Text(
                        "Set daily, weekly, monthly, or provider-specific limits to track utilization and remaining spend."
                    )
                } actions: {
                    Button("Add Budget") { editorTarget = .new }
                }
                .accessibilityIdentifier(AccessibilityID.budgetsEmpty)
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(progress) { item in
                            BudgetRow(
                                progress: item,
                                providerName: item.budget.providerID.map { integrations.displayName(for: $0) },
                                onEdit: { editorTarget = .existing(item.budget) },
                                onDelete: { budgetPendingDeletion = item.budget }
                            )
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 720, alignment: .leading)
                }
                .accessibilityIdentifier(AccessibilityID.section(.budgets))
            }
        }
        .toolbar {
            ToolbarItem {
                Button {
                    editorTarget = .new
                } label: {
                    Label("Add Budget", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editorTarget) { target in
            BudgetEditorView(budget: target.budget)
                .environment(model)
        }
        .confirmationDialog(
            "Delete this budget?",
            isPresented: Binding(
                get: { budgetPendingDeletion != nil },
                set: { if !$0 { budgetPendingDeletion = nil } }
            ),
            presenting: budgetPendingDeletion
        ) { budget in
            Button("Delete", role: .destructive) {
                budgetPendingDeletion = nil
                Task { await model.deleteBudget(id: budget.id) }
            }
        } message: { budget in
            Text("\(budget.period.displayName) budget will be removed.")
        }
        .navigationTitle(DashboardSection.budgets.title)
    }
}

private struct BudgetRow: View {
    let progress: BudgetProgress
    let providerName: String?
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BudgetProgressView(progress: progress, providerName: providerName)

            HStack {
                Spacer()
                Button("Edit", action: onEdit)
                Button("Delete", role: .destructive, action: onDelete)
            }
            .buttonStyle(.borderless)
            .font(.callout)
        }
    }
}

private enum BudgetEditorTarget: Identifiable {
    case new
    case existing(Budget)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let budget): "existing-\(budget.id.uuidString)"
        }
    }

    var budget: Budget? {
        switch self {
        case .new: nil
        case .existing(let budget): budget
        }
    }
}
