import SwiftUI

struct AssessmentFeedbackSheet: View {
    let feedback: String
    let request: TutorFeedbackRequest?
    let onGenerated: (String, UUID) -> Void
    let onContinue: () -> Void
    @State private var generator = TutorFeedbackGenerator()

    var body: some View {
        NavigationStack {
            ScrollView {
                if case .generating(let stage) = generator.status {
                    ProgressView(stage.rawValue + "…")
                        .padding()
                } else if case .failed(let reason) = generator.status {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No se pudo generar la explicación con IA. Se muestra la explicación disponible.")
                        Text(reason).textSelection(.enabled)
                        if let output = generator.rejectedOutput {
                            DisclosureGroup("Ver respuesta rechazada para diagnóstico") {
                                Text("La respuesta puede incluir lo que escribiste. Revísala antes de compartirla.")
                                Text(verbatim: output.isEmpty ? "(La respuesta está vacía)" : output)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding()
                }
                if generator.status == .finished {
                    Text("La explicación generada por IA puede contener errores.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
                FeedbackText(feedback: feedback)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("Feedback")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue", action: onContinue)
                }
            }
        }
        .interactiveDismissDisabled()
        .task {
            guard let request else { return }
            if let result = await generator.generate(request) {
                onGenerated(result, request.question.id)
            }
        }
    }
}
