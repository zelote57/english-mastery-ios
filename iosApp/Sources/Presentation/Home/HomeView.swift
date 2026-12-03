import SwiftUI

struct HomeView: View {
    @State private var viewModel: HomeViewModel
    @State private var showingTutorSetup = false
    @Environment(\.colorScheme) private var colorScheme

    init(coordinator: AppCoordinator) {
        _viewModel = State(initialValue: HomeViewModel(coordinator: coordinator))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HomeHeaderView(
                        userName: viewModel.user?.name ?? "Learner",
                        streakDays: viewModel.user?.streakDays ?? 0,
                        progressFraction: viewModel.overallProgressFraction,
                        activePhase: viewModel.phases.first { $0.id == viewModel.user?.currentPhaseId }
                    )
                    ForEach(viewModel.phases) { phase in
                        PhaseHeaderView(phase: phase) {
                            ForEach(viewModel.skills(for: phase)) { skill in
                                SkillRowView(
                                    skill: skill,
                                    state: viewModel.displayState(skill: skill, phase: phase)
                                ) {
                                    viewModel.openSkill(skill)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(LearningStyle.background(colorScheme))
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("AI Tutor") { showingTutorSetup = true }
            }
            .sheet(isPresented: $showingTutorSetup) {
                TutorModelSetupView(manager: viewModel.tutorModel) {
                    showingTutorSetup = false
                }
            }
        }
    }
}
