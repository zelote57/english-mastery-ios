import SwiftUI

struct AssessmentFeedbackSheet: View {
    let feedback: String
    let onContinue: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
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
    }
}
