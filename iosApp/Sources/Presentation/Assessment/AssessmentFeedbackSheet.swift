import SwiftUI

struct AssessmentFeedbackSheet: View {
    let feedback: String
    let request: TutorFeedbackRequest?
    let onContinue: () -> Void
    @State private var generator = TutorFeedbackGenerator()
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FeedbackText(feedback: feedback)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .learningCard()

                    if request != nil {
                        ExperimentalTutorCard(generator: generator)
                    }
                }
                .padding()
            }
            .navigationTitle("Feedback")
            .safeAreaInset(edge: .bottom) {
                Button("Continue", action: onContinue)
                    .buttonStyle(LearningButtonStyle())
                    .padding()
                    .background(LearningStyle.background(colorScheme))
            }
            .learningScreen()
        }
        .interactiveDismissDisabled()
        .task {
            guard let request else { return }
            _ = await generator.generate(request)
        }
    }
}

private struct ExperimentalTutorCard: View {
    let generator: TutorFeedbackGenerator

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label("Tutor IA", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                Text("En pruebas")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.15))
                    .foregroundStyle(.orange)
                    .clipShape(Capsule())
            }
            Text("Explicación experimental en fase de pruebas. Usa la regla superior como referencia principal.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            switch generator.status {
            case .idle:
                EmptyView()
            case .generating(let stage):
                ProgressView(stage.rawValue + "…")
                    .padding(.top, 4)
                if !generator.streamedText.isEmpty {
                    Text(generator.streamedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .finished:
                if let output = generator.output {
                    FeedbackText(feedback: output)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .failed(let reason):
                Text("No se pudo generar la explicación experimental.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let output = generator.rejectedOutput {
                    DisclosureGroup("Ver respuesta rechazada para diagnóstico") {
                        Text("La respuesta puede incluir lo que escribiste. Revísala antes de compartirla.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(verbatim: output.isEmpty ? "(La respuesta está vacía)" : output)
                            .font(.footnote)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .learningCard()
    }
}
