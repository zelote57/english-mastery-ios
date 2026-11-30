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
                    case .downloading, .verifying:
                        self.status = progress.map { .downloading($0) } ?? .verifying
                    default:
                        break
                    }
                }
            }
            status = .ready
        } catch {
            status = error is CancellationError || Task.isCancelled
                ? .notInstalled : .failed(error.localizedDescription)
        }
    }
}
