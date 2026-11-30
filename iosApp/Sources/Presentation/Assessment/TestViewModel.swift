import Foundation
import Observation

@Observable
@MainActor
final class TestViewModel {
    let questions: [Question]
    let skill: Skill
    let inputController = QuestionInputController()
    private(set) var submissions: [QuestionSubmission] = []
    private(set) var currentIndex = 0
    private(set) var feedback = ""
    var showingFeedback = false
    var errorMessage: String?

    init(skill: Skill, questions: [Question], attempts: [Attempt]) {
        self.skill = skill
        let history = attempts.filter { $0.skillId == skill.id && $0.attemptType == .skillAssessment }
        let answered = Set(history.flatMap(\.answers).map(\.questionId))
        let missed = Set(history.flatMap(\.answers).filter { $0.pointsEarned == 0 }.map(\.questionId))
        let bank = questions.filter { $0.skillId == skill.id }.shuffled()
        let priority = bank.filter { !answered.contains($0.id) || missed.contains($0.id) }
        let rest = bank.filter { answered.contains($0.id) && !missed.contains($0.id) }
        self.questions = Array((priority + rest).prefix(15))
        if self.questions.count < 15 {
            errorMessage = "This skill does not have enough questions for an assessment."
        } else if let first = self.questions.first {
            inputController.load(question: first)
        }
    }

    var currentQuestion: Question? {
        questions.indices.contains(currentIndex) ? questions[currentIndex] : nil
    }

    func submit(onComplete: ([QuestionSubmission]) throws -> Void) {
        guard questions.count == 15, let question = currentQuestion, inputController.canSubmit,
              submissions.count == currentIndex, !showingFeedback else { return }
        let answer = inputController.currentAnswerString
        let grade = ScoringEngine.grade(answer: answer, for: question)
        let explanation = grade.pointsEarned == 0 ? AssessmentFeedback.make(skill: skill, question: question, answer: answer) : nil
        submissions.append(QuestionSubmission(question: question, userAnswer: answer, ragFeedback: explanation))
        if let explanation {
            feedback = explanation
            showingFeedback = true
        } else {
            advance(onComplete: onComplete)
        }
    }

    func advance(onComplete: ([QuestionSubmission]) throws -> Void) {
        guard submissions.count == currentIndex + 1 else { return }
        showingFeedback = false
        if submissions.count == questions.count {
            do {
                try onComplete(submissions)
                errorMessage = nil
            } catch {
                errorMessage = "Unable to save this assessment. Please try again."
            }
        } else {
            currentIndex += 1
            inputController.load(question: questions[currentIndex])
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
