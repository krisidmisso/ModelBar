import SwiftUI

/// Sheet for entering an integration credential. Values are written to the
/// configured credential store and are never shown again after saving.
struct CredentialEditorSheet: View {
    let integration: Integration
    let requirement: CredentialRequirement

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""

    private var trimmedValue: String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var title: String {
        if integration.connectionState == .connected {
            return "Replace \(requirement.label) for \(integration.displayName)"
        }
        return "Connect \(integration.displayName)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            SecureField(requirement.label, text: $value)
                .textFieldStyle(.roundedBorder)
            Text("Stored locally in macOS Keychain. Never shown after saving.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") {
                    value = ""
                    dismiss()
                }
                Button("Save") {
                    let credential = value
                    value = ""
                    dismiss()
                    Task {
                        await model.saveCredential(
                            credential,
                            for: integration.id,
                            kind: requirement.kind
                        )
                    }
                }
                .disabled(trimmedValue.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
