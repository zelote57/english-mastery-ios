import SwiftUI

struct SkillRowView: View {
    let skill: Skill
    let state: SkillDisplayState
    let onTap: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                stateIcon
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(skill.skillCode)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                    Text(skill.topic)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(state == .locked ? .secondary : .primary)
                        .multilineTextAlignment(.leading)
                    Text(stateText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if skill.bestScore > 0 {
                    Text("\(Int(skill.bestScore * 100))%")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(skill.isPassed ? LearningStyle.secondary(colorScheme) : .secondary)
                        .accessibilityLabel("Best score \(Int(skill.bestScore * 100)) percent")
                }
                if state != .locked {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(minHeight: 52)
            .learningCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state == .locked)
        .accessibilityLabel(accessibilityLabel)
    }

    private var stateIcon: some View {
        switch state {
        case .passed:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(LearningStyle.secondary(colorScheme)).font(.title3)
        case .skippedPassed:
            Image(systemName: "forward.circle.fill").foregroundStyle(LearningStyle.secondary(colorScheme)).font(.title3)
        case .available:
            Image(systemName: "circle").foregroundStyle(LearningStyle.primary(colorScheme)).font(.title3)
        case .locked:
            Image(systemName: "lock.circle.fill").foregroundStyle(.gray).font(.title3)
        }
    }

    private var accessibilityLabel: String {
        let scoreText = skill.bestScore > 0 ? ", best score \(Int(skill.bestScore * 100))%" : ""
        return "\(skill.topic)\(scoreText), \(stateText)"
    }

    private var stateText: String {
        switch state {
        case .passed: "Passed"
        case .skippedPassed: "Optional practice"
        case .available: "Available"
        case .locked: "Locked"
        }
    }
}
