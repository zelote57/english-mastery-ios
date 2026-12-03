import SwiftUI
import Charts

struct SkillDetailView: View {
    let coordinator: AppCoordinator
    let skill: Skill
    @Environment(\.colorScheme) private var colorScheme

    private var attempts: [Attempt] {
        coordinator.attempts.filter { $0.skillId == skill.id && $0.attemptType == .skillAssessment }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(skill.topic).font(.title2.bold())
                    LabeledContent("Best score", value: "\(Int(skill.bestScore * 100))%")
                    LabeledContent("Official attempts", value: "\(attempts.count)")
                }
                .listRowBackground(LearningStyle.surface(colorScheme))
                Section("Last 5 attempts") {
                    let recent = Attempt.recentSkillAttempts(for: skill.id, in: attempts)
                    if recent.isEmpty {
                        Text("No attempts yet").foregroundStyle(.secondary)
                    } else {
                        Chart(recent) { attempt in
                            LineMark(x: .value("Date", attempt.timestamp), y: .value("Score", attempt.score))
                            PointMark(x: .value("Date", attempt.timestamp), y: .value("Score", attempt.score))
                        }
                        .chartYScale(domain: 0...1)
                        .frame(height: 160)
                        ForEach(recent) { attempt in
                            LabeledContent {
                                Text("\(Int(attempt.score * 100))%")
                            } label: {
                                Text(attempt.timestamp, style: .date)
                            }
                        }
                    }
                }
                .listRowBackground(LearningStyle.surface(colorScheme))
                Button("Start Test") { coordinator.openTest(for: skill) }
                    .buttonStyle(LearningButtonStyle())
                    .listRowBackground(LearningStyle.background(colorScheme))
            }
            .scrollContentBackground(.hidden)
            .learningScreen()
            .navigationTitle(skill.skillCode)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back to Home") { coordinator.returnHome() }
                }
            }
        }
    }
}
