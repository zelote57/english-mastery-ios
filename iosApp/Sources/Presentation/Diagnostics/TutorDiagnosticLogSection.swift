#if RAG_DIAGNOSTICS
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct TutorDiagnosticLogSection: View {
    let model: TutorDiagnosticViewModel
    @State private var copied = false

    var body: some View {
        Section("Registro de ejecución (Logs)") {
            ShareLink("Compartir / Guardar log (.txt)", item: model.logFileURL)
            Button(copied ? "Log copiado al portapapeles" : "Copiar log completo") {
                #if canImport(UIKit)
                UIPasteboard.general.string = model.fullLogText()
                copied = true
                #endif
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
                copied = false
            }
            .disabled(model.isRunning)
        }
    }
}
#endif
