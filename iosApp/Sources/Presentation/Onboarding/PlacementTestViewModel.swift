import Foundation
import Observation

@Observable
@MainActor
final class PlacementTestViewModel {
    let questions: [Question]
    let skills: [Skill]
    let shuffleOptions: Bool
    let inputController = QuestionInputController()

    private(set) var currentIndex: Int = 0
    private(set) var submissions: [QuestionSubmission] = []
    private(set) var completionOutcome: PlacementOutcome?
    private(set) var feedback = ""
    var showingFeedback = false
    var submissionError: String?

    init(questions: [Question], skills: [Skill], shuffleOptions: Bool = true) {
        self.questions = questions
        self.skills = skills
        self.shuffleOptions = shuffleOptions
        if let first = questions.first {
            inputController.load(question: first, shuffleOptions: shuffleOptions)
        }
    }

    var currentQuestion: Question? {
        guard questions.indices.contains(currentIndex) else { return nil }
        return questions[currentIndex]
    }

    var isLastQuestion: Bool {
        currentIndex + 1 >= questions.count
    }

    var progressFraction: Double {
        guard !questions.isEmpty else { return 0.0 }
        return Double(currentIndex + 1) / Double(questions.count)
    }

    func submitCurrentAnswer(
        onComplete: ([QuestionSubmission]) throws -> PlacementOutcome
    ) {
        guard completionOutcome == nil, !showingFeedback,
              let question = currentQuestion,
              inputController.canSubmit else {
            return
        }
        if submissions.count == currentIndex {
            guard let skill = skills.first(where: { $0.id == question.skillId }) else {
                submissionError = "This placement question has no matching skill."
                return
            }
            let answer = inputController.currentAnswerString
            let grade = ScoringEngine.grade(answer: answer, for: question)
            let explanation = grade.isCorrect ? nil : AssessmentFeedback.make(
                skill: skill, question: question, answer: answer
            )
            submissions.append(QuestionSubmission(question: question, userAnswer: answer, ragFeedback: explanation))
            if let explanation {
                feedback = explanation
                showingFeedback = true
                return
            }
        }
        advance(onComplete: onComplete)
    }

    func advance(onComplete: ([QuestionSubmission]) throws -> PlacementOutcome) {
        guard submissions.count == currentIndex + 1 else { return }
        showingFeedback = false
        if currentIndex + 1 < questions.count {
            currentIndex += 1
            inputController.load(question: questions[currentIndex], shuffleOptions: shuffleOptions)
            submissionError = nil
        } else {
            do {
                completionOutcome = try onComplete(submissions)
                submissionError = nil
            } catch {
                submissionError = "Unable to save placement results. Please try again."
            }

            func applyTutorFeedback(_ explanation: String, questionID: UUID) {
                guard showingFeedback, submissions.count == currentIndex + 1,
                      submissions[currentIndex].question.id == questionID else { return }
                let submission = submissions[currentIndex]
                submissions[currentIndex] = QuestionSubmission(
                    question: submission.question, userAnswer: submission.userAnswer, ragFeedback: explanation
                )
                feedback = explanation
            }
        }
    }
}
