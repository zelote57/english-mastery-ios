import SwiftData
import XCTest
@testable import EnglishMastery

@MainActor
final class AssessmentFlowTests: XCTestCase {
    func testIncompletePlacementDoesNotStartOrPersist() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        let id = try XCTUnwrap(coordinator.questions.first(where: \.isPlacementEligible)).id
        coordinator.questions.removeAll { $0.id == id }
        coordinator.beginPlacementTest()
        XCTAssertEqual(coordinator.appState, .onboarding)
        XCTAssertNotNil(coordinator.errorMessage)
        XCTAssertFalse(try XCTUnwrap(coordinator.currentUser).hasCompletedOnboarding)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<AttemptModel>()), 0)
    }

    func testInvalidPlacementSubmissionsCannotPersist() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        coordinator.beginPlacementTest()
        let first = try XCTUnwrap(coordinator.placementQuestions.first)
        let duplicate = Array(repeating: QuestionSubmission(question: first, userAnswer: first.correctAnswer), count: 18)
        XCTAssertThrowsError(try coordinator.completePlacementTest(submissions: duplicate))
        XCTAssertFalse(try XCTUnwrap(coordinator.currentUser).hasCompletedOnboarding)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<AttemptModel>()), 0)
        let valid = coordinator.placementQuestions.map {
            QuestionSubmission(question: $0, userAnswer: $0.correctAnswer)
        }
        _ = try coordinator.completePlacementTest(submissions: valid)
        XCTAssertTrue(try XCTUnwrap(coordinator.currentUser).hasCompletedOnboarding)
        XCTAssertThrowsError(try coordinator.completePlacementTest(submissions: valid))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<AttemptModel>()), 1)
    }

    func testPlacementExplainsMistakesAndPersistsFeedback() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        coordinator.beginPlacementTest()
        XCTAssertTrue(coordinator.placementQuestions.allSatisfy { QuestionFeedback.rule(for: $0.id) != nil })
        let viewModel = PlacementTestViewModel(
            questions: coordinator.placementQuestions, skills: coordinator.skills, shuffleOptions: false
        )
        let first = try XCTUnwrap(viewModel.currentQuestion)
        viewModel.inputController.selectedChoice = try XCTUnwrap(first.distractors.first)
        viewModel.submitCurrentAnswer { try coordinator.completePlacementTest(submissions: $0) }
        XCTAssertTrue(viewModel.showingFeedback)
        XCTAssertEqual(viewModel.currentIndex, 0)
        XCTAssertTrue(viewModel.feedback.contains(try XCTUnwrap(QuestionFeedback.rule(for: first.id))))
        let explanation = "Explicación generada."
        viewModel.applyTutorFeedback(explanation, questionID: first.id)
        viewModel.submitCurrentAnswer { try coordinator.completePlacementTest(submissions: $0) }
        XCTAssertEqual(viewModel.submissions.count, 1)
        viewModel.advance { try coordinator.completePlacementTest(submissions: $0) }
        viewModel.applyTutorFeedback("Resultado tardío.", questionID: first.id)
        XCTAssertEqual(viewModel.submissions.first?.ragFeedback, explanation)
        for index in 1..<18 {
            let question = try XCTUnwrap(viewModel.currentQuestion)
            if question.questionType == .multipleChoice {
                viewModel.inputController.selectedChoice = question.correctAnswer
            } else {
                viewModel.inputController.textAnswer = question.correctAnswer
            }
            if index == 17 {
                viewModel.submitCurrentAnswer { _ in throw AppCoordinator.AssessmentError.missingProgress }
                XCTAssertNotNil(viewModel.submissionError)
                XCTAssertEqual(viewModel.submissions.count, 18)
            }
            viewModel.submitCurrentAnswer { try coordinator.completePlacementTest(submissions: $0) }
        }
        let outcome = try XCTUnwrap(viewModel.completionOutcome)
        XCTAssertEqual(outcome.targetPhase.level, .a1)
        XCTAssertEqual(outcome.attempt?.answers.first?.ragFeedback, explanation)
        let saved = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<AttemptModel>()).first?.toDomain())
        let savedAnswer = try XCTUnwrap(saved.answers.first { $0.questionId == first.id })
        XCTAssertEqual(savedAnswer.ragFeedback, explanation)
        XCTAssertEqual(savedAnswer.pointsEarned, 0)
    }

    func testAssessmentPersistsFeedbackAndDrillDoesNotChangeProgress() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        coordinator.startFromScratch()
        let user = try XCTUnwrap(coordinator.currentUser)
        let skill = try XCTUnwrap(coordinator.skills.first { $0.phaseId == user.currentPhaseId })
        let bank = (0..<16).map { index in
            Question(skillId: skill.id, prompt: "Question \(index)", correctAnswer: "correct",
                     distractors: ["wrong"], questionType: .multipleChoice)
        }
        coordinator.questions = bank
        coordinator.openTest(for: skill)
        let viewModel = TestViewModel(skill: skill, questions: bank, attempts: [])
        XCTAssertEqual(viewModel.questions.count, 15)
        XCTAssertEqual(Set(viewModel.questions.map(\.id)).count, 15)

        viewModel.inputController.selectedChoice = "wrong"
        viewModel.submit { try coordinator.completeSkillTest(submissions: $0) }
        XCTAssertTrue(viewModel.showingFeedback)
        XCTAssertEqual(viewModel.currentIndex, 0)
        XCTAssertTrue(viewModel.feedback.contains("### 📘 Regla clave"))
        let first = try XCTUnwrap(viewModel.currentQuestion)
        viewModel.applyTutorFeedback("Explicación generada.", questionID: first.id)
        viewModel.advance { try coordinator.completeSkillTest(submissions: $0) }
        viewModel.applyTutorFeedback("Resultado tardío.", questionID: first.id)
        for _ in 1..<15 {
            viewModel.inputController.selectedChoice = "correct"
            viewModel.submit { try coordinator.completeSkillTest(submissions: $0) }
        }
        XCTAssertEqual(coordinator.appState, .reviewingFeedback)
        let attempt = try XCTUnwrap(coordinator.activeAttempt)
        XCTAssertEqual(attempt.score, 14.0 / 15.0, accuracy: 0.0001)
        XCTAssertEqual(attempt.answers.first { $0.pointsEarned == 0 }?.ragFeedback, "Explicación generada.")
        XCTAssertEqual(coordinator.activeSkill?.isPassed, true)

        let context = ModelContext(container)
        let saved = try XCTUnwrap(context.fetch(FetchDescriptor<AttemptModel>()).first?.toDomain())
        XCTAssertEqual(saved.answers.count, 15)
        XCTAssertEqual(saved.answers.first { $0.pointsEarned == 0 }?.ragFeedback, "Explicación generada.")
        let beforeUser = try XCTUnwrap(coordinator.currentUser)
        let beforeSkill = try XCTUnwrap(coordinator.activeSkill)
        let drill = MistakeDrillViewModel(attempt: attempt, questions: bank)
        drill.inputController.selectedChoice = "wrong"
        drill.submit()
        XCTAssertEqual(drill.drill.completedCount, 0)
        drill.continueDrill()
        drill.inputController.selectedChoice = "correct"
        drill.submit()
        XCTAssertTrue(drill.drill.isCompleted)
        XCTAssertEqual(coordinator.currentUser, beforeUser)
        XCTAssertEqual(coordinator.activeSkill, beforeSkill)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<AttemptModel>()), 1)
    }

    func testTypoShowsFeedbackAndSaveFailureCanBeRetried() throws {
        let skill = Skill(skillCode: "A1-01", topic: "Pronouns", phaseId: UUID())
        let bank = (0..<15).map { index in
            Question(skillId: skill.id, prompt: "Question \(index)", correctAnswer: "worked", questionType: .fillBlank)
        }
        let viewModel = TestViewModel(skill: skill, questions: bank, attempts: [])
        viewModel.inputController.textAnswer = "workd"
        viewModel.submit { _ in XCTFail("Should not finish yet") }
        XCTAssertTrue(viewModel.showingFeedback)
        XCTAssertEqual(viewModel.submissions.first?.userAnswer, "workd")
        XCTAssertNotNil(viewModel.submissions.first?.ragFeedback)
        XCTAssertEqual(viewModel.currentIndex, 0)
        viewModel.advance { _ in XCTFail("Should not finish yet") }
        for _ in 1..<14 {
            viewModel.inputController.textAnswer = "worked"
            viewModel.submit { _ in XCTFail("Should not finish yet") }
        }
        viewModel.inputController.textAnswer = "worked"
        viewModel.submit { _ in throw AppCoordinator.AssessmentError.missingProgress }
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.submissions.count, 15)
        var savedCount = 0
        viewModel.advance { submissions in savedCount = submissions.count }
        XCTAssertEqual(savedCount, 15)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testShortQuestionBankCannotStartAssessment() {
        let skill = Skill(skillCode: "A1-01", topic: "Pronouns", phaseId: UUID())
        let viewModel = TestViewModel(skill: skill, questions: [], attempts: [])
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertNil(viewModel.currentQuestion)
    }

    func testTutorGenerationSuccessFailureAndCancellation() async {
        let skill = Skill(skillCode: "A1-01", topic: "Pronouns", phaseId: UUID())
        let question = Question(skillId: skill.id, prompt: "Choose", correctAnswer: "it", questionType: .fillBlank)
        let generator = TutorFeedbackGenerator()
        func request(_ tutor: FakeFeedbackTutor) -> TutorFeedbackRequest {
            TutorFeedbackRequest(tutor: tutor, question: question, skill: skill, level: .a1, answer: "wrong")
        }

        let success = await generator.generate(request(FakeFeedbackTutor(shouldFail: false)))
        XCTAssertEqual(success, "Explicación generada.")
        XCTAssertEqual(generator.output, "Explicación generada.")
        XCTAssertEqual(generator.streamedText, "Explicación generada.")
        XCTAssertEqual(generator.status, .finished)
        let failure = await generator.generate(request(FakeFeedbackTutor(shouldFail: true)))
        XCTAssertNil(failure)
        XCTAssertNil(generator.output)
        XCTAssertEqual(generator.status, .failed("Cargando el modelo de IA: error MLX (7)."))
        let rejectedRequest = TutorFeedbackRequest(
            tutor: RejectedFeedbackTutor(), question: question, skill: skill, level: .a1, answer: "wrong"
        )
        let rejected = await generator.generate(rejectedRequest)
        XCTAssertNil(rejected)
        XCTAssertEqual(generator.rejectedOutput, "Formato inesperado")
        XCTAssertEqual(generator.status, .failed("La explicación generada no cumplió el formato requerido: secciones incompletas."))
        _ = await generator.generate(request(FakeFeedbackTutor(shouldFail: false)))
        XCTAssertNil(generator.rejectedOutput)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await generator.generate(request(FakeFeedbackTutor(shouldFail: false)))
        }
        let cancelledResult = await cancelled.value
        XCTAssertNil(cancelledResult)
        XCTAssertEqual(generator.status, .idle)
    }

    func testTutorRejectsMalformedOrExcessiveFeedback() {
        let valid = "Escribiste go, pero con el sujeto she en presente simple debes usar goes."
        XCTAssertTrue(LocalTutor.isValidOutput(valid))

        let withAccidentalHeader = """
        ### 💡 ¿Qué ocurrió?
        **Regla clave:** \(valid)
        """
        let cleanedHeader = LocalTutor.normalizeOutput(withAccidentalHeader)
        XCTAssertEqual(cleanedHeader.cleaned, valid)
        XCTAssertNil(cleanedHeader.error)

        XCTAssertFalse(LocalTutor.isValidOutput("Hola"))
        XCTAssertEqual(LocalTutor.outputError("   "), "respuesta vacía")
        XCTAssertEqual(LocalTutor.outputError("Contexto de referencia: algo de texto"), "repitió el prompt")

        let truncatedWithCompleteSentence = "Primera oración completa en español. Segunda oración inconclusa"
        let trimmed = LocalTutor.normalizeOutput(truncatedWithCompleteSentence, reachedTokenLimit: true)
        XCTAssertEqual(trimmed.cleaned, "Primera oración completa en español.")
        XCTAssertNil(trimmed.error)

        XCTAssertEqual(
            LocalTutor.outputError("Solo un fragmento sin punto final", reachedTokenLimit: true),
            "límite de generación alcanzado"
        )

        let looped = "En inglés plural se usa boxes. Two boys. Two boys. Two boys."
        let deduplicated = LocalTutor.normalizeOutput(looped)
        XCTAssertEqual(deduplicated.cleaned, "En inglés plural se usa boxes. Two boys.")
        XCTAssertEqual(LocalTutor.outputError("Hola. Hola. Hola."), "bucle repetitivo")

        let typoQuestion = Question(
            skillId: UUID(), prompt: "Translate", correctAnswer: "student", questionType: .translation
        )
        XCTAssertNotNil(LocalTutor.errorHint(for: typoQuestion, answer: "studnt"))

        XCTAssertTrue(
            LocalTutor.isValidOutput(
                "Respuesta escrita: \"last yesterday\". Lo correcto es usar \"yesterday\" sin \"last\"."
            )
        )

        let chunk = KnowledgeChunk(
            sourceFile: "test.md",
            content: "# A1: Simple present\n\nUse -s with he/she/it.\n\n- ❌ “She work every day.” → ✅ “She works every day.”",
            level: .a1,
            topic: "Present",
            chunkIndex: 0
        )
        let focused = LocalTutor.focusedContext(from: [chunk], hasVerifiedRule: true)
        XCTAssertTrue(focused.contains("Use -s with he/she/it."))
        XCTAssertFalse(focused.contains("She work every day"))
        XCTAssertTrue(LocalTutor.focusedContext(from: [chunk], hasVerifiedRule: false).contains("She work every day"))

        let xTypoQuestion = Question(
            skillId: UUID(), prompt: "Translate", correctAnswer: "We saw some birds", questionType: .translation
        )
        let xHint = LocalTutor.errorHint(for: xTypoQuestion, answer: "xWe saw some birds")
        XCTAssertTrue(xHint?.contains("'xWe'") == true && xHint?.contains("'We'") == true)
        XCTAssertTrue(xHint?.contains("sobrante al inicio") == true)

        let reorderQuestion = Question(
            skillId: UUID(), prompt: "Order", correctAnswer: "We should get up early", questionType: .reorder
        )
        let reorderHint = LocalTutor.errorHint(for: reorderQuestion, answer: "Get should we up early")
        XCTAssertTrue(reorderHint?.contains("'Get'") == true && reorderHint?.contains("'We'") == true)
        XCTAssertTrue(reorderHint?.contains("We should") == true)
        XCTAssertFalse(reorderHint?.contains("posición") == true)

        let missingAuxQuestion = Question(
            skillId: UUID(), prompt: "Choose", correctAnswer: "is going to", questionType: .multipleChoice
        )
        let missingAuxHint = LocalTutor.errorHint(for: missingAuxQuestion, answer: "going to")
        XCTAssertTrue(missingAuxHint?.contains("Faltó 'is'") == true)

        let extraWordQuestion = Question(
            skillId: UUID(), prompt: "Choose", correctAnswer: "yesterday", questionType: .multipleChoice
        )
        let extraWordHint = LocalTutor.errorHint(for: extraWordQuestion, answer: "last yesterday")
        XCTAssertTrue(extraWordHint?.contains("Sobra 'last'") == true)

        XCTAssertEqual(
            TutorModelStore.retryDecision(
                for: URLError(.networkConnectionLost), attempt: 0, maxAttempts: 3, hadResumeData: false
            ),
            .retry(useResumeData: true)
        )
        XCTAssertEqual(
            TutorModelStore.retryDecision(
                for: TutorModelStore.StoreError.invalidResponse("model.safetensors"),
                attempt: 1, maxAttempts: 3, hadResumeData: true
            ),
            .retry(useResumeData: false)
        )
        XCTAssertEqual(
            TutorModelStore.retryDecision(
                for: URLError(.notConnectedToInternet), attempt: 0, maxAttempts: 3, hadResumeData: false
            ),
            .fail
        )
        XCTAssertEqual(
            TutorModelStore.retryDecision(
                for: URLError(.networkConnectionLost), attempt: 2, maxAttempts: 3, hadResumeData: true
            ),
            .fail
        )
    }

    func testTutorPromptUsesSpecificDifferenceAndPreservesTime() {
        let question = Question(
            skillId: UUID(), prompt: "If you had reminded me, I ___ forgotten.",
            correctAnswer: "wouldn't have", questionType: .multipleChoice
        )
        let prompt = LocalTutor.buildPrompt(
            question: question, answer: "wouldn't",
            verifiedRule: "A past result uses would have and a past participle.",
            context: "The result is in the past."
        )
        XCTAssertTrue(prompt.contains("Faltó 'have'"))
        XCTAssertTrue(prompt.contains("Respuesta escrita: wouldn't"))
        XCTAssertTrue(prompt.contains("Respuesta aceptada: wouldn't have"))
        XCTAssertTrue(prompt.contains("The result is in the past."))
        XCTAssertTrue(LocalTutor.instructions.contains("tiempo del enunciado"))
        XCTAssertTrue(LocalTutor.instructions.contains("alternativa es incorrecta sin evidencia"))
        XCTAssertEqual(
            LocalTutor.outputError("Explica la diferencia en esta pregunta y cómo reconocer el patrón."),
            "repitió el prompt"
        )
    }

    func testAnimalPronounFallbackContrastsSubjectAndPossessive() throws {
        let id = try XCTUnwrap(UUID(uuidString: "73cd2535-87d6-5c0b-8035-964c513aea02"))
        let rule = try XCTUnwrap(QuestionFeedback.rule(for: id))
        XCTAssertTrue(rule.contains("sujeto antes de **is**"))
        XCTAssertTrue(rule.contains("**Its** indica posesión"))
    }

    func testPrepositionFeedbackUsesQuestionRuleAndAcknowledgesUnrecognizedAlternatives() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        let skill = try XCTUnwrap(coordinator.skills.first { $0.skillCode == "A2_ADV-01" })
        let bank = coordinator.questions.filter { $0.skillId == skill.id }
        XCTAssertEqual(bank.count, 16)
        XCTAssertTrue(bank.allSatisfy { QuestionFeedback.rule(for: $0.id) != nil })
        let question = try XCTUnwrap(bank.first { $0.correctAnswer == "The picture is on the wall" })
        let viewModel = TestViewModel(skill: skill, questions: Array(repeating: question, count: 15), attempts: [])
        viewModel.inputController.textAnswer = "The picture is in the wall"
        viewModel.submit { _ in XCTFail("Should not finish yet") }
        XCTAssertTrue(viewModel.showingFeedback)
        XCTAssertTrue(viewModel.feedback.contains("Usa **on**"))
        XCTAssertTrue(viewModel.feedback.contains("puede ser válida"))
        XCTAssertTrue(viewModel.feedback.contains("The picture is on the wall"))
        XCTAssertEqual(viewModel.submissions.first?.ragFeedback, viewModel.feedback)
    }

    func testEveryCurriculumQuestionHasSpecificFeedback() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        XCTAssertEqual(coordinator.questions.count, 464)
        for question in coordinator.questions {
            XCTAssertNotNil(QuestionFeedback.rule(for: question.id), question.prompt)
        }
        let dog = try XCTUnwrap(coordinator.questions.first {
            $0.correctAnswer == "It" && $0.prompt.contains("dog")
        })
        XCTAssertEqual(ScoringEngine.grade(answer: "She", for: dog).pointsEarned, 1)
        XCTAssertTrue(try XCTUnwrap(QuestionFeedback.rule(for: dog.id)).contains("También se aceptan"))
    }

    func testFeedbackExplainsRepresentativeB1AndB2Mistakes() throws {
        let container = try DataLayer.makeModelContainer(inMemory: true)
        try CurriculumSeeder.seedIfNeeded(in: container.mainContext)
        let coordinator = AppCoordinator(modelContext: container.mainContext)
        coordinator.loadInitialState()
        let examples = [
            ("I really enjoy ___ novels", "to read", "enjoy", "reading"),
            ("Remember ___ the door", "locking", "to lock", "remember locking"),
            ("The hotel was noisy", "furthermore", "Nevertheless", "contraste")
        ]
        for (prompt, answer, expectedRule, contrast) in examples {
            let question = try XCTUnwrap(coordinator.questions.first { $0.prompt.contains(prompt) })
            let skill = try XCTUnwrap(coordinator.skills.first { $0.id == question.skillId })
            XCTAssertEqual(ScoringEngine.grade(answer: answer, for: question).pointsEarned, 0)
            let feedback = AssessmentFeedback.make(skill: skill, question: question, answer: answer)
            XCTAssertTrue(feedback.contains(expectedRule))
            XCTAssertTrue(feedback.contains(contrast))
            XCTAssertTrue(feedback.contains(answer))
        }
    }

    func testPreviouslyMissedAndUnseenQuestionsArePrioritized() {
        let skill = Skill(skillCode: "A1-01", topic: "Pronouns", phaseId: UUID())
        let bank = (0..<16).map { index in
            Question(skillId: skill.id, prompt: "\(index)", correctAnswer: "yes", questionType: .multipleChoice)
        }
        let attemptId = UUID()
        let answers = bank.prefix(15).enumerated().map { index, question in
            AnswerRecord(attemptId: attemptId, questionId: question.id, userAnswer: "yes",
                         pointsEarned: index == 0 ? 0 : 1)
        }
        let attempt = Attempt(id: attemptId, userId: UUID(), skillId: skill.id, score: 0.9,
                              earnedPoints: 14, totalQuestions: 15, correctAnswers: 14, answers: answers)
        let viewModel = TestViewModel(skill: skill, questions: bank, attempts: [attempt])
        let selected = Set(viewModel.questions.map(\.id))
        XCTAssertTrue(selected.contains(bank[0].id))
        XCTAssertTrue(selected.contains(bank[15].id))
    }
}

private struct FakeFeedbackTutor: FeedbackTutor {
    let shouldFail: Bool

    func explain(
        question: Question, skill: Skill, level: PhaseLevel, answer: String,
        progress: @Sendable (TutorStage) async -> Void
    ) async throws -> String {
        try await explain(question: question, skill: skill, level: level, answer: answer, progress: progress) { _ in }
    }

    func explain(
        question: Question, skill: Skill, level: PhaseLevel, answer: String,
        progress: @Sendable (TutorStage) async -> Void,
        partialOutput: @Sendable (String) async -> Void
    ) async throws -> String {
        if shouldFail { throw LocalTutor.TutorError.failed(.loading, "MLX", 7) }
        await partialOutput("Explicación")
        return "Explicación generada."
    }

}

private struct RejectedFeedbackTutor: FeedbackTutor {
    func explain(
        question: Question, skill: Skill, level: PhaseLevel, answer: String,
        progress: @Sendable (TutorStage) async -> Void
    ) async throws -> String {
        throw LocalTutor.TutorError.invalidOutput("Formato inesperado", "secciones incompletas")
    }
}
