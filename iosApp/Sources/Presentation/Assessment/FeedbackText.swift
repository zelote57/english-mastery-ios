import SwiftUI

struct FeedbackText: View {
    let feedback: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(feedback.components(separatedBy: "\n").enumerated()), id: \.offset) { item in
                let line = item.element
                if line.hasPrefix("### ") {
                    Text(LocalizedStringKey(String(line.dropFirst(4))))
                        .font(.headline)
                        .padding(.top, 8)
                } else if line.isEmpty {
                    Spacer().frame(height: 4)
                } else {
                    Text(LocalizedStringKey(line))
                }
            }
        }
    }
}
