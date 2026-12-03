import SwiftUI

struct HomeHeaderView: View {
    let userName: String
    let streakDays: Int
    let progressFraction: Double
    let activePhase: Phase?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Hello, \(userName)!")
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                if streakDays > 0 {
                    Label("\(streakDays)", systemImage: "flame.fill")
                        .foregroundStyle(LearningStyle.primary(colorScheme))
                        .fontWeight(.semibold)
                        .accessibilityLabel("\(streakDays) day streak")
                }
            }
            if let activePhase {
                Text("Phase \(activePhase.title) — \(activePhase.cambridgeAlignment)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: progressFraction)
                .tint(LearningStyle.secondary(colorScheme))
                .accessibilityLabel("Overall progress: \(Int(progressFraction * 100))%")
            Text("\(Int(progressFraction * 100))% complete")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .learningCard()
    }
}
