import SwiftUI

struct PhaseHeaderView<Content: View>: View {
    let phase: Phase
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(phase.level.rawValue)
                    .font(.caption)
                    .fontWeight(.bold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(phaseColor.opacity(0.15))
                    .foregroundStyle(phaseColor)
                    .clipShape(Capsule())
                VStack(alignment: .leading, spacing: 2) {
                    Text(phase.title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Text(phase.cambridgeAlignment)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                phaseStatusIcon
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)

            content()
        }
    }

    private var phaseColor: Color {
        switch phase.status {
        case .completed, .skippedPassed: LearningStyle.secondary(colorScheme)
        case .available: LearningStyle.primary(colorScheme)
        case .locked: .secondary
        }
    }

    private var phaseStatusIcon: some View {
        switch phase.status {
        case .completed:
            Image(systemName: "checkmark.seal.fill").foregroundStyle(LearningStyle.secondary(colorScheme))
        case .skippedPassed:
            Image(systemName: "forward.fill").foregroundStyle(LearningStyle.secondary(colorScheme))
        case .available:
            Image(systemName: "circle.fill").foregroundStyle(LearningStyle.primary(colorScheme))
        case .locked:
            Image(systemName: "lock.fill").foregroundStyle(.gray)
        }
    }
}
