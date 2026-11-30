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
                if generator.status == .generating {
                    ProgressView("Preparing AI feedback on your device...")
                        .padding()
                } else if generator.status == .failed {
                    Text("AI feedback is unavailable. Showing standard feedback.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding()
                }
                if generator.status == .finished {
                    Text("AI-generated explanations may contain mistakes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
                Text(LocalizedStringKey(feedback))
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
