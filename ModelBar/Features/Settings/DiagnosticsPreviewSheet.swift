import SwiftUI
import UniformTypeIdentifiers

/// Plain-text document used to save a diagnostics report locally.
struct DiagnosticsReportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
            let text = String(data: data, encoding: .utf8)
        else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.text = text
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

/// Snapshot captured when the user opens the diagnostics preview so the sheet
/// always renders the report generated at presentation time.
nonisolated struct DiagnosticsPreview: Identifiable, Equatable, Sendable {
    let id = UUID()
    let report: String
    let fileName: String
}

/// Shows a privacy-safe diagnostics report for review before the user chooses
/// to copy or save it. Nothing is uploaded automatically.
struct DiagnosticsPreviewSheet: View {
    let report: String
    let fileName: String

    @Environment(\.dismiss) private var dismiss
    @State private var isExporting = false
    @State private var showingExportError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diagnostics Report")
                .font(.title2.bold())
            Text("Review this report before sharing. Nothing is uploaded automatically.")
                .foregroundStyle(.secondary)

            ScrollView {
                Text(report)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier(AccessibilityID.diagnosticsPreviewReport)
            }
            .frame(minWidth: 520, minHeight: 320)
            .border(Color.secondary.opacity(0.25))

            HStack {
                Button("Copy") {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(report, forType: .string)
                }
                .accessibilityIdentifier(AccessibilityID.diagnosticsCopy)

                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier(AccessibilityID.diagnosticsCancel)

                Spacer()

                Button("Save…") {
                    isExporting = true
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier(AccessibilityID.diagnosticsSave)
            }
        }
        .padding()
        .frame(minWidth: 560, minHeight: 420)
        .fileExporter(
            isPresented: $isExporting,
            document: DiagnosticsReportDocument(text: report),
            contentType: .plainText,
            defaultFilename: fileName
        ) { result in
            if case .failure = result {
                showingExportError = true
            }
        }
        .alert("Could not save diagnostics report.", isPresented: $showingExportError) {
            Button("OK", role: .cancel) {}
        }
    }
}
