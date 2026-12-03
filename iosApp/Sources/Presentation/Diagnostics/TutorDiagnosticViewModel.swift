#if RAG_DIAGNOSTICS
import Foundation
import Observation

@Observable
@MainActor
final class TutorDiagnosticViewModel {
    let manager = TutorModelManager()
    var offlineConfirmed = false
    var errorMessage: String?
    private(set) var statusMessage: String?
    private(set) var report: TutorDiagnosticReport?
    private(set) var suite: TutorDiagnosticSuite?
    private(set) var isRunning = false
    private(set) var stage = ""
    private(set) var logTail = ""
    private var runner: TutorDiagnosticRunner?
    private var task: Task<Void, Never>?

    func prepare() async {
        DiagnosticLog.shared.installCrashHandlers()
        DiagnosticLog.shared.record("diagnosticView:prepare:begin", includeTelemetry: true)
        await manager.refresh()
        do {
            let runner = try TutorDiagnosticRunner()
            self.runner = runner
            report = try await runner.load()
            suite = try await runner.defaultSuite()
            DiagnosticLog.shared.record(
                "diagnosticView:prepare:ready modelStatus=\(manager.status) cases=\(suite?.cases.count ?? 0) completed=\(report?.results.count ?? 0)"
            )
        } catch {
            errorMessage = error.localizedDescription
            DiagnosticLog.shared.record("diagnosticView:prepare:error \(error)")
        }
        refreshLog()
    }

    func importSuite(_ url: URL) async {
        do {
            guard let runner else { throw TutorDiagnosticError.missingResource("diagnóstico") }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard data.count <= 3_000_000 else { throw TutorDiagnosticError.invalidSuite("archivo demasiado grande") }
            let imported = try JSONDecoder().decode(TutorDiagnosticSuite.self, from: data)
            try await runner.validate(imported)
            suite = imported
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selectSuite(pilot: Bool) async {
        do {
            guard let runner else { throw TutorDiagnosticError.missingResource("diagnóstico") }
            if pilot {
                suite = try await runner.pilotSuite()
            } else {
                suite = try await runner.defaultSuite()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func run(new: Bool) {
        if let supportError = LocalTutor.deviceSupportError() {
            errorMessage = supportError
            DiagnosticLog.shared.record("diagnosticView:run:blocked \(supportError)", includeTelemetry: true)
            refreshLog()
            return
        }
        guard !isRunning, offlineConfirmed, manager.status == .ready, let runner, let suite else {
            DiagnosticLog.shared.record(
                "diagnosticView:run:ignored running=\(isRunning) offline=\(offlineConfirmed) status=\(manager.status)"
            )
            refreshLog()
            return
        }
        isRunning = true
        errorMessage = nil
        statusMessage = nil
        DiagnosticLog.shared.record("diagnosticView:run:begin new=\(new)", includeTelemetry: true)
        refreshLog()
        let tutor = manager.tutor
        task = Task {
            defer {
                isRunning = false
                stage = ""
                task = nil
                DiagnosticLog.shared.record("diagnosticView:run:finished", includeTelemetry: true)
                refreshLog()
            }
            do {
                var initial: TutorDiagnosticReport
                if new {
                    initial = try await runner.start(suite: suite)
                    report = initial
                } else if let report {
                    initial = report
                } else {
                    initial = try await runner.start(suite: suite)
                    report = initial
                }
                if ProcessInfo.processInfo.thermalState != .nominal { try await waitForCooling() }
                while initial.results.count < initial.suite.cases.count {
                    try Task.checkCancellation()
                    do {
                        initial = try await runBatch(initial, runner: runner, tutor: tutor)
                        report = initial
                        if let fatalError = initial.results.last?.error,
                           fatalError.contains("MLX:") || fatalError.contains("Metal Apple6") || fatalError.contains("6 GB de RAM") {
                            errorMessage = fatalError
                            statusMessage = "Prueba detenida por incompatibilidad o error del motor MLX."
                            return
                        }
                    } catch TutorDiagnosticError.thermalPressure {
                        DiagnosticLog.shared.record("diagnosticView:thermalPause", includeTelemetry: true)
                        guard let saved = try await runner.load() else {
                            throw TutorDiagnosticError.missingResource("informe guardado")
                        }
                        initial = saved
                        report = saved
                    }
                    if initial.results.count < initial.suite.cases.count { try await waitForCooling() }
                }
                statusMessage = "Prueba terminada. Exporta el informe para revisar los resultados."
            } catch is CancellationError {
                DiagnosticLog.shared.record("diagnosticView:run:cancelled", includeTelemetry: true)
                if statusMessage == nil { statusMessage = "Prueba pausada. El caso interrumpido se repetirá al continuar." }
                do {
                    report = try await runner.load()
                } catch {
                    errorMessage = "No se pudo recuperar el informe: \(error.localizedDescription)"
                }
            } catch {
                DiagnosticLog.shared.record("diagnosticView:run:error \(error)", includeTelemetry: true)
                errorMessage = error.localizedDescription
                do {
                    report = try await runner.load()
                } catch {
                    errorMessage = "No se pudo recuperar el informe: \(error.localizedDescription)"
                }
            }
        }
    }

    func pause() { task?.cancel() }

    private func waitForCooling() async throws {
        stage = "Esperando que el dispositivo se enfríe..."
        var cooling = TutorCooling()
        while true {
            try await Task.sleep(for: .seconds(5))
            if cooling.observe(ProcessInfo.processInfo.thermalState, elapsed: 5) { return }
        }
    }

    private func runBatch(
        _ initial: TutorDiagnosticReport, runner: TutorDiagnosticRunner, tutor: LocalTutor
    ) async throws -> TutorDiagnosticReport {
        var thermalInterruption = false
        var monitorError: String?
        let batch = Task {
            try await runner.runBatch(
                report: initial, limit: 6,
                explain: { question, skill, level, answer, progress, retrieved in
                    try await tutor.explain(
                        question: question, skill: skill, level: level, answer: answer,
                        progress: progress, retrieved: retrieved
                    )
                },
                progress: { stage in await MainActor.run { self.stage = stage.rawValue } },
                updated: { report in await MainActor.run { self.report = report } }
            )
        }
        let monitor = Task {
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(2))
                    try await runner.sampleInFlight()
                    if TutorDiagnosticRunner.shouldPause(for: ProcessInfo.processInfo.thermalState) {
                        thermalInterruption = true
                        batch.cancel()
                        return
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                monitorError = error.localizedDescription
                batch.cancel()
            }
        }
        defer { monitor.cancel() }
        do {
            return try await withTaskCancellationHandler {
                try await batch.value
            } onCancel: {
                batch.cancel()
            }
        } catch {
            try Task.checkCancellation()
            if let monitorError { throw TutorDiagnosticError.invalidSuite("no se pudo guardar la medición: \(monitorError)") }
            if thermalInterruption { throw TutorDiagnosticError.thermalPressure }
            throw error
        }
    }

    func exportReport() -> Data? {
        guard let report else { return nil }
        return encode(report)
    }

    func exportSuite() -> Data? {
        guard let suite else { return nil }
        return encode(suite)
    }

    var logFileURL: URL {
        DiagnosticLog.shared.fileURL
    }

    func fullLogText() -> String {
        refreshLog()
        let content = DiagnosticLog.shared.readText()
        return content.isEmpty ? "No hay registros todavía." : content
    }

    func refreshLog() {
        logTail = DiagnosticLog.shared.tail(lines: 40)
    }

    func clearLog() {
        DiagnosticLog.shared.clear()
        refreshLog()
    }

    private func encode<T: Encodable>(_ value: T) -> Data? {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(value)
        } catch {
            errorMessage = "No se pudo preparar el archivo: \(error.localizedDescription)"
            return nil
        }
    }
}
#endif
