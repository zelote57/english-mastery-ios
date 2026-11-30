import Foundation
import Observation

@Observable
@MainActor
final class TutorFeedbackGenerator {
    enum Status: Equatable {
        case idle
        case generating(TutorStage)
        case finished
        case failed(String)
    }

    private(set) var status: Status = .idle

    func generate(_ request: TutorFeedbackRequest) async -> String? {
        status = .generating(.checking)
        do {
            let result = try await request.tutor.explain(
                question: request.question, skill: request.skill,
                level: request.level, answer: request.answer,
                progress: { stage in await MainActor.run { self.status = .generating(stage) } }
            )
            try Task.checkCancellation()
            status = .finished
            return result
        } catch {
            status = error is CancellationError || Task.isCancelled
                ? .idle : .failed(error.localizedDescription)
            return nil
        }
    }
}
