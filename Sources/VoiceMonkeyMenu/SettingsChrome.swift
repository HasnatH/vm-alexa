import SwiftUI

enum SettingsChrome {
    static let hoverFill = Color.primary.opacity(0.12)
    static let hoverRadius: CGFloat = 8
}

struct SettingsSectionDescription: View {
    var text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(AppFonts.ui(.caption))
            .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsStatusText: View {
    var text: String
    var isError: Bool = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(AppFonts.ui(.caption))
            .foregroundStyle(isError ? Theme.color("Error", scheme: scheme) : Theme.color("Text Secondary", scheme: scheme))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsColumnHeader: View {
    var titles: [String]

    var body: some View {
        HStack {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: index == 0 ? nil : .infinity, alignment: .leading)
            }
        }
    }
}

struct SettingsEmptyRow: View {
    var text: String

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
    }
}
