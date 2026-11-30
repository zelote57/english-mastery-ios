import SwiftUI

struct ModelGateView: View {
    let coordinator: AppCoordinator
    @State private var checkingModel = true

    var body: some View {
        if checkingModel {
            ProgressView("Comprobando el tutor de IA sin conexión...")
                .task {
                    await coordinator.tutorModel.refresh()
                    if coordinator.tutorModel.status == .ready {
                        coordinator.loadInitialState()
                    }
                    checkingModel = false
                }
        } else if coordinator.modelGateStatus == .loading {
            TutorModelSetupView(manager: coordinator.tutorModel) {
                coordinator.loadInitialState()
            }
        } else {
            VStack(spacing: 20) {
                switch coordinator.modelGateStatus {
                case .loading:
                    ProgressView("Preparing offline curriculum...")
                case .downloading(let progress):
                    ProgressView("Downloading AI tutor...", value: progress, total: 1.0)
                case .ready:
                    ProgressView("Loading your learning path...")
                case .error(let message):
                    ContentUnavailableView {
                        Label("Unable to Load Curriculum", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Retry") {
                            coordinator.loadInitialState()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground))
        }
    }
}
