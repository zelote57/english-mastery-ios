#if RAG_DIAGNOSTICS
import SwiftUI
import UniformTypeIdentifiers

struct TutorDiagnosticView: View {
    @State private var model = TutorDiagnosticViewModel()
    @State private var document: TutorDiagnosticDocument?
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var confirmRestart = false
    @State private var filename = "tutor-diagnostic"
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            TutorDiagnosticModelSection(manager: model.manager)
            Section("Prueba sin conexión") {
                Text("Después de descargar el modelo, desactiva internet. Mantén la app abierta: iOS puede suspender la prueba en segundo plano.")
                Toggle("Confirmo que el dispositivo está sin conexión", isOn: $model.offlineConfirmed)
                    .disabled(model.isRunning)
                Text("La muestra predeterminada tiene 58 casos; también puedes elegir el piloto de 6 casos. Entre lotes de hasta 6, la app espera 30 segundos con estado térmico nominal antes de continuar automáticamente.")
                Text("Si el teléfono se calienta, pausa la prueba y desconéctalo. La protección térmica no garantiza evitar cierres o calentamiento.")
                Text("Si cambias de app, la prueba se pausa y debes reanudarla manualmente.")
                if model.isRunning {
                    ProgressView(model.stage.isEmpty ? "Preparando..." : model.stage)
                    Button("Pausar") { model.pause() }
                } else {
                    let unsupported = LocalTutor.deviceSupportError() != nil
                    Button(model.report == nil ? "Iniciar prueba" : "Continuar prueba") { model.run(new: false) }
                        .disabled(unsupported || !model.offlineConfirmed || model.manager.status != .ready || model.suite == nil ||
                                  (model.report.map { $0.results.count == $0.suite.cases.count } ?? false))
                    if model.report != nil {
                        Button("Iniciar informe nuevo", role: .destructive) { confirmRestart = true }
                            .disabled(unsupported || !model.offlineConfirmed || model.manager.status != .ready || model.suite == nil)
                    }
                }
            }
            if let report = model.report {
                Section("Informe") {
                    LabeledContent("Completadas", value: "\(report.results.count) / \(report.suite.cases.count)")
                    LabeledContent("Formato aceptado", value: "\(report.results.filter { $0.structuralValidation == "aceptado" }.count)")
                    LabeledContent("Errores o formato rechazado", value: "\(report.results.filter { $0.error != nil }.count)")
                    Text("Un formato aceptado no demuestra que la explicación sea correcta.")
                    if report.inProgress != nil {
                        Text("Hay un caso sin completar; se repetirá al continuar. Exporta el informe para conservar sus mediciones.")
                    }
                    Button("Exportar informe JSON") { export(model.exportReport(), name: "tutor-diagnostic-report") }
                }
            }
            Section("Escenarios") {
                Button("Usar piloto de 6 casos") { Task { await model.selectSuite(pilot: true) } }
                    .disabled(model.isRunning)
                Button("Usar muestra completa de 58 casos") { Task { await model.selectSuite(pilot: false) } }
                    .disabled(model.isRunning)
                if let suite = model.suite {
                    LabeledContent("Preparados para informe nuevo", value: "\(suite.cases.count)")
                }
                Button("Importar escenarios JSON") { showingImporter = true }.disabled(model.isRunning)
                Button("Exportar escenarios JSON") { export(model.exportSuite(), name: "tutor-diagnostic-scenarios") }
                    .disabled(model.suite == nil)
                Text("La importación prepara el próximo informe; no modifica el informe guardado. Usa únicamente datos sintéticos, no respuestas reales de estudiantes.")
            }
            TutorDiagnosticLogSection(model: model)
            if let status = model.statusMessage { Text(status) }
            if let error = model.errorMessage { Text(error).foregroundStyle(.red) }
        }
        .scrollContentBackground(.hidden)
        .learningScreen()
        .navigationTitle("Diagnóstico del tutor")
        .navigationBarBackButtonHidden(model.isRunning)
        .task { await model.prepare() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.pause() }
        }
        .confirmationDialog("Se reemplazará el informe guardado. Expórtalo primero si deseas conservarlo.", isPresented: $confirmRestart) {
            Button("Reemplazar informe", role: .destructive) { model.run(new: true) }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): Task { await model.importSuite(url) }
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
        .fileExporter(isPresented: $showingExporter, document: document, contentType: .json, defaultFilename: filename) {
            if case .failure(let error) = $0 { model.errorMessage = error.localizedDescription }
        }
    }

    private func export(_ data: Data?, name: String) {
        guard let data else { return }
        filename = name
        document = TutorDiagnosticDocument(data: data)
        showingExporter = true
    }
}

private struct TutorDiagnosticModelSection: View {
    let manager: TutorModelManager

    var body: some View {
        Section("Modelo local") {
            Text("Esta app tiene almacenamiento independiente. Descarga el tutor de aproximadamente 1,8 GB aunque ya esté instalado en la app principal.")
            if let supportError = LocalTutor.deviceSupportError() {
                Text(supportError)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            switch manager.status {
            case .checking:
                ProgressView("Comprobando el modelo...")
            case .notInstalled:
                Button("Descargar tutor de IA") { manager.startDownload() }
            case .downloading(let progress):
                ProgressView("Descargando: \(Int(progress * 100)) %", value: progress)
                Text("Mantén la app abierta; la descarga no se reanuda si se interrumpe.")
                Button("Cancelar descarga") { manager.cancelDownload() }
            case .verifying:
                ProgressView("Verificando archivos...")
                Button("Cancelar descarga") { manager.cancelDownload() }
            case .ready:
                Label("Tutor instalado", systemImage: "checkmark.circle")
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                Button("Reintentar descarga") { manager.startDownload() }
            }
        }
    }
}

private struct TutorDiagnosticDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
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
