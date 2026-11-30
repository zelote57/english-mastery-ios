#if RAG_DIAGNOSTICS
import Foundation
import Observation

@Observable
@MainActor
final class TutorDiagnosticViewModel {
    let manager = TutorModelManager()
    var offlineConfirmed = false
    var errorMessage: String?
    private(set) var report: TutorDiagnosticReport?
    private(set) var suite: TutorDiagnosticSuite?
    private(set) var isRunning = false
    private(set) var stage = ""
    private var runner: TutorDiagnosticRunner?
    private var task: Task<Void, Never>?

    func prepare() async {
        await manager.refresh()
        do {
            let runner = try TutorDiagnosticRunner()
            self.runner = runner
            report = try await runner.load()
            suite = try await runner.defaultSuite()
        } catch {
            errorMessage = error.localizedDescription
        }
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

    func run(new: Bool) {
        guard !isRunning, offlineConfirmed, manager.status == .ready, let runner, let suite else { return }
        isRunning = true
        errorMessage = nil
        let tutor = manager.tutor
        task = Task {
            defer { isRunning = false; stage = ""; task = nil }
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
                while initial.results.count < initial.suite.cases.count {
                    try Task.checkCancellation()
                    initial = try await runner.runBatch(
                        report: initial, limit: 10,
                        explain: { question, skill, level, answer, progress, retrieved in
                            try await tutor.explain(
                                question: question, skill: skill, level: level, answer: answer,
                                progress: progress, retrieved: retrieved
                            )
                        },
                        progress: { stage in await MainActor.run { self.stage = stage.rawValue } },
                        updated: { report in await MainActor.run { self.report = report } }
                    )
                    report = initial
                }
            } catch is CancellationError {
                stage = "Prueba pausada"
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func pause() { task?.cancel() }

    func exportReport() -> Data? {
        guard let report else { return nil }
        return encode(report)
    }

    func exportSuite() -> Data? {
        guard let suite else { return nil }
        return encode(suite)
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
