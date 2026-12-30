import SwiftUI
import VoiceMonkeyCore

enum Theme {
    static func hex(_ name: String, scheme: ColorScheme) -> String {
        let table = scheme == .dark ? ThemeTokens.dark : ThemeTokens.light
        return table[name] ?? "#000000"
    }

    static func color(_ name: String, scheme: ColorScheme) -> Color {
        Color(hex: hex(name, scheme: scheme))
    }

    static func buttonLabel(kind: ThemeButtonKind, scheme: ColorScheme) -> Color {
        switch (scheme, kind) {
        case (.dark, _):
            return Color(hex: ThemeTokens.buttonLabelDark)
        case (_, .accent):
            return Color(hex: ThemeTokens.buttonLabelDark)
        default:
            return Color(hex: ThemeTokens.buttonLabelLight)
        }
    }
}

enum ThemeButtonKind {
    case primary
    case secondary
    case accent
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

struct ThemePrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFonts.ui(.body, weight: .semibold))
            .foregroundStyle(Theme.buttonLabel(kind: .primary, scheme: scheme))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.color(configuration.isPressed ? "Primary Pressed" : "Primary Action", scheme: scheme))
            )
    }
}
