#if RAG_DIAGNOSTICS
import SwiftUI
import UniformTypeIdentifiers

struct TutorDiagnosticLogSection: View {
    let model: TutorDiagnosticViewModel
    @State private var logDocument: TutorDiagnosticTextDocument?
    @State private var showingLogExporter = false

    var body: some View {
        Section("Registro de ejecución (Logs)") {
            Button("Exportar log (.txt)") {
                logDocument = TutorDiagnosticTextDocument(data: model.exportLogData())
                showingLogExporter = true
            }
            DisclosureGroup("Ver últimos registros") {
                if model.logTail.isEmpty {
                    Text("Sin registros todavía.")
                        .foregroundStyle(.secondary)
                } else {
                    Text(verbatim: model.logTail)
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                }
            }
            Button("Limpiar log", role: .destructive) {
                model.clearLog()
            }
            .disabled(model.isRunning)
        }
        .fileExporter(
            isPresented: $showingLogExporter,
            document: logDocument,
            contentType: .plainText,
            defaultFilename: "tutor-diagnostic-log"
        ) { result in
            if case .failure(let error) = result {
                model.errorMessage = error.localizedDescription
            }
        }
    }
}

private struct TutorDiagnosticTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
#endif
