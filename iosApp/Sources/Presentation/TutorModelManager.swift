import Foundation
import Observation

@Observable
@MainActor
final class TutorModelManager {
    enum Status: Equatable {
        case checking
        case notInstalled
        case downloading
        case ready
        case failed(String)
    }

    private let store: TutorModelStore
    let tutor: LocalTutor
    private(set) var status: Status = .checking

    init() {
        let store = TutorModelStore()
        self.store = store
        self.tutor = LocalTutor(store: store)
    }

    func refresh() async {
        do {
            _ = try await store.installedDirectory()
            status = .ready
        } catch TutorModelStore.StoreError.notInstalled {
            status = .notInstalled
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func download() async {
        guard status != .downloading else { return }
        status = .downloading
        do {
            try await store.install()
            status = .ready
        } catch {
            status = error is CancellationError || Task.isCancelled
                ? .notInstalled : .failed(error.localizedDescription)
        }
    }
}
