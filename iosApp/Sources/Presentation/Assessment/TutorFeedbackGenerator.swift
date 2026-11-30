import Foundation
import Observation

@Observable
@MainActor
final class TutorFeedbackGenerator {
    enum Status: Equatable {
        case idle
        case generating
        case finished
        case failed
    }

    private(set) var status: Status = .idle

    func generate(_ request: TutorFeedbackRequest) async -> String? {
        status = .generating
        do {
            let result = try await request.tutor.explain(
                question: request.question, skill: request.skill,
                level: request.level, answer: request.answer
            )
            try Task.checkCancellation()
            status = .finished
            return result
        } catch {
            status = error is CancellationError || Task.isCancelled ? .idle : .failed
            return nil
        }
    }
}
