import SwiftUI

struct TutorModelSetupView: View {
    let manager: TutorModelManager
    let onContinue: () -> Void
    @State private var downloadTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "brain.head.profile").font(.largeTitle)
            Text("Offline AI Tutor").font(.title2.bold())
            Text("Optional download: Qwen2.5 1.5B from Hugging Face, approximately 0.9 GB. After installation, explanations run on your device without internet. Standard feedback remains available without the model.")
                .multilineTextAlignment(.center)
            switch manager.status {
            case .checking:
                ProgressView("Checking model...")
            case .downloading:
                ProgressView("Downloading and verifying the model...")
                Button("Cancel Download") { downloadTask?.cancel() }
            case .ready:
                Label("AI tutor installed", systemImage: "checkmark.circle")
                Button("Continue", action: onContinue).buttonStyle(.borderedProminent)
            case .notInstalled:
                downloadButtons
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                downloadButtons
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await manager.refresh() }
        .onDisappear { downloadTask?.cancel() }
    }

    private var downloadButtons: some View {
        VStack(spacing: 12) {
            Button("Download AI Tutor") {
                downloadTask = Task { await manager.download() }
            }
            .buttonStyle(.borderedProminent)
            Button("Continue Without AI", action: onContinue)
        }
    }
}
