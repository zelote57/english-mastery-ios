import Foundation
import Observation

@Observable
@MainActor
final class TutorModelManager {
    enum Status: Equatable {
        case checking
        case notInstalled
        case downloading(Double)
        case verifying
        case ready
        case failed(String)
    }

    private let store: TutorModelStore
    let tutor: LocalTutor
    private(set) var status: Status = .checking
    private var downloadTask: Task<Void, Never>?

    init() {
        let store = TutorModelStore()
        self.store = store
        self.tutor = LocalTutor(store: store)
    }

    func refresh() async {
        if case .downloading = status { return }
        if status == .verifying { return }
        do {
            _ = try await store.installedDirectory()
            status = .ready
        } catch TutorModelStore.StoreError.notInstalled {
            status = .notInstalled
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func startDownload() {
        guard downloadTask == nil else { return }
        status = .downloading(0)
        downloadTask = Task { await download() }
    }

    func cancelDownload() {
        downloadTask?.cancel()
    }

    private func download() async {
        defer { downloadTask = nil }
        do {
            try await store.install { progress in
                Task { @MainActor in
                    switch self.status {
                    case .downloading(let current):
                        if let progress {
                            self.status = .downloading(max(current, min(progress, 1.0)))
                        } else {
                            self.status = .verifying
                        }
                    case .verifying:
                        if let progress, progress < 1.0 {
                            self.status = .downloading(progress)
                        }
                    default:
                        break
                    }
                }
            }
            status = .ready
        } catch {
            status = error is CancellationError || Task.isCancelled
                ? .notInstalled : .failed(Self.downloadError(error))
        }
    }

    private static func downloadError(_ error: Error) -> String {
        guard let error = error as? URLError else { return error.localizedDescription }
        switch error.code {
        case .networkConnectionLost:
            return "Se perdió la conexión durante la descarga. Vuelve a intentarlo."
        case .notConnectedToInternet:
            return "No hay conexión a internet. Conéctate y vuelve a intentarlo."
        case .timedOut:
            return "La descarga agotó el tiempo de espera. Vuelve a intentarlo."
        default:
            return "No se pudo completar la descarga (error de red \(error.errorCode))."
        }
    }
}
