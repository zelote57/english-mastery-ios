import SwiftUI

struct FeedbackView: View {
    let coordinator: AppCoordinator
    let skill: Skill
    let attempt: Attempt
    @Environment(\.colorScheme) private var colorScheme

    private var missed: [AnswerRecord] {
        attempt.answers.filter { $0.pointsEarned == 0 }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if attempt.score >= 0.80 {
                        CelebrationView()
                    }

                    LabeledContent("Score", value: "\(Int(attempt.score * 100))%")
                        .font(.title2.weight(.bold))
                    LabeledContent("Points", value: "\(attempt.earnedPoints.formatted()) / \(attempt.totalQuestions)")
                }
                .listRowBackground(LearningStyle.surface(colorScheme))
                if !missed.isEmpty {
                    Section("Missed Questions") {
                        ForEach(missed) { answer in
                            DisclosureGroup(
                                coordinator.questions.first { $0.id == answer.questionId }?.prompt ?? "Question"
                            ) {
                                if let feedback = answer.ragFeedback {
                                    FeedbackText(feedback: feedback)
                                }
                            }
                        }
                    }
                    .listRowBackground(LearningStyle.surface(colorScheme))
                    Section {
                        Button("Practice Missed Questions") { coordinator.appState = .mistakeDrill }
                            .buttonStyle(LearningButtonStyle())
                        Text("Practice does not change your official score.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(LearningStyle.surface(colorScheme))
                }
                Section {
                    Button("Retry Test") { coordinator.openTest(for: skill) }
                    if let next = coordinator.nextSkill {
                        Button("Next Skill") { coordinator.openSkill(next) }
                    }
                    Button("Back to Home") { coordinator.returnHome() }
                }
                .listRowBackground(LearningStyle.surface(colorScheme))
            }
            .scrollContentBackground(.hidden)
            .learningScreen()
            .navigationTitle("Results")
        }
    }
}

private struct CelebrationView: View {
    @State private var animate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack {
            Image(systemName: "party.popper.fill")
                .rotationEffect(.degrees(animate ? 15 : -15))
                .scaleEffect(animate ? 1.2 : 1)
            Text("Great work!")
            Image(systemName: "sparkles")
                .scaleEffect(animate ? 1.2 : 0.8)
        }
        .font(.title2.bold())
        .foregroundStyle(LearningStyle.secondary(colorScheme))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatCount(3, autoreverses: true)) {
                animate = true
            }
        }
    }
}
