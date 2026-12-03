import SwiftUI

enum LearningStyle {
    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 19 / 255, green: 20 / 255, blue: 17 / 255)
            : Color(red: 252 / 255, green: 249 / 255, blue: 244 / 255)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 32 / 255, green: 32 / 255, blue: 29 / 255) : .white
    }

    static func primary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 1, green: 181 / 255, blue: 157 / 255)
            : Color(red: 155 / 255, green: 47 / 255, blue: 0)
    }

    static func onPrimary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 93 / 255, green: 24 / 255, blue: 0) : .white
    }

    static func secondary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 128 / 255, green: 213 / 255, blue: 203 / 255)
            : Color(red: 0, green: 106 / 255, blue: 99 / 255)
    }
}

struct LearningScreen: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .tint(LearningStyle.primary(colorScheme))
            .background(LearningStyle.background(colorScheme).ignoresSafeArea())
    }
}

struct LearningCard: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LearningStyle.surface(colorScheme), in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(LearningStyle.primary(colorScheme).opacity(0.18), lineWidth: 1)
            }
    }
}

struct LearningButtonStyle: ButtonStyle {
    var secondary = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(secondary: Bool = false) {
        self.secondary = secondary
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 12)
            .foregroundStyle(secondary ? LearningStyle.primary(colorScheme) : LearningStyle.onPrimary(colorScheme))
            .background(
                secondary ? LearningStyle.surface(colorScheme) : LearningStyle.primary(colorScheme),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(LearningStyle.primary(colorScheme).opacity(secondary ? 0.4 : 0), lineWidth: 1)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    func learningScreen() -> some View {
        modifier(LearningScreen())
    }

    func learningCard() -> some View {
        modifier(LearningCard())
    }
}
