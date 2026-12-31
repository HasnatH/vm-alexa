import AppKit
import SwiftUI
import VoiceMonkeyCore

enum DockMetrics {
    static let sidebar: CGFloat = 210
    static let rail: CGFloat = 68
    static let submenu: CGFloat = 200
    static let mainPadding: CGFloat = 22
    static let settingsPaddingX: CGFloat = 28
    static let fieldHeight: CGFloat = 40
}

extension Theme {
    static func sidebarText(selected: Bool, scheme: ColorScheme) -> Color {
        if selected {
            return scheme == .dark ? Color(hex: "#F0F2EF") : Color(hex: "#F5F5F2")
        }
        return Color(hex: "#B1BBB9")
    }

    static func sidebarSelected(scheme: ColorScheme) -> Color {
        Color(hex: ThemeTokens.dark["Surface Selected"] ?? "#354B42")
    }
}

extension View {
    func dockHitTarget() -> some View {
        contentShape(Rectangle())
    }

    func dockTip(_ text: String) -> some View {
        modifier(DockTipModifier(text: text))
    }

    func dockTipHost() -> some View {
        modifier(DockTipHostModifier())
    }

    func dockPointer(_ cursor: NSCursor = .pointingHand) -> some View {
        modifier(DockPointerModifier(cursor: cursor))
    }
}

private struct DockPointerModifier: ViewModifier {
    var cursor: NSCursor
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background {
                DockPointerCatcher(cursor: cursor, enabled: isEnabled)
            }
            .onContinuousHover { phase in
                switch phase {
                case .active:
                    hovering = true
                    applyCursor()
                case .ended:
                    hovering = false
                    NSCursor.arrow.set()
                }
            }
            .onHover { inside in
                hovering = inside
                if inside {
                    applyCursor()
                } else {
                    NSCursor.arrow.set()
                }
            }
            .onDisappear {
                if hovering {
                    NSCursor.arrow.set()
                    hovering = false
                }
            }
            .modifier(DockPointerStyleModifier(enabled: isEnabled))
    }

    private func applyCursor() {
        if isEnabled {
            cursor.set()
        } else {
            NSCursor.arrow.set()
        }
    }
}

private struct DockPointerStyleModifier: ViewModifier {
    var enabled: Bool

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.pointerStyle(enabled ? .link : .default)
        } else {
            content
        }
    }
}

private struct DockPointerCatcher: NSViewRepresentable {
    var cursor: NSCursor
    var enabled: Bool

    func makeNSView(context: Context) -> DockPointerNSView {
        let view = DockPointerNSView()
        view.cursor = cursor
        view.enabled = enabled
        return view
    }

    func updateNSView(_ nsView: DockPointerNSView, context: Context) {
        nsView.cursor = cursor
        nsView.enabled = enabled
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}

private final class DockPointerNSView: NSView {
    var cursor: NSCursor = .pointingHand
    var enabled = true
    private var tracking: NSTrackingArea?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        window?.invalidateCursorRects(for: self)
        updateTrackingAreas()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func resetCursorRects() {
        discardCursorRects()
        if enabled {
            addCursorRect(bounds, cursor: cursor)
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        applyCursor()
    }

    override func mouseEntered(with event: NSEvent) {
        applyCursor()
    }

    override func mouseMoved(with event: NSEvent) {
        applyCursor()
    }

    override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    private func applyCursor() {
        if enabled {
            cursor.set()
        } else {
            NSCursor.arrow.set()
        }
    }
}

struct DockMetaLine<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4, content: content)
    }
}

private struct DockTipPreference: Equatable {
    var text: String
    var anchor: Anchor<CGRect>
}

private struct DockTipPreferenceKey: PreferenceKey {
    static var defaultValue: DockTipPreference? = nil

    static func reduce(value: inout DockTipPreference?, nextValue: () -> DockTipPreference?) {
        if let next = nextValue() {
            value = next
        }
    }
}

private struct DockTipModifier: ViewModifier {
    var text: String
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering = $0 }
            .anchorPreference(key: DockTipPreferenceKey.self, value: .bounds) { anchor in
                hovering && !text.isEmpty ? DockTipPreference(text: text, anchor: anchor) : nil
            }
            .accessibilityHint(text)
    }
}

private struct DockTipHostModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(DockTipPreferenceKey.self) { tip in
            GeometryReader { proxy in
                if let tip {
                    DockTipBubble(text: tip.text, scheme: scheme)
                        .modifier(DockTipPlacement(target: proxy[tip.anchor], container: proxy.size))
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private struct DockTipBubble: View {
    var text: String
    var scheme: ColorScheme

    var body: some View {
        Text(text)
            .font(AppFonts.ui(.caption, weight: .medium))
            .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .fixedSize(horizontal: true, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: "#101820"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
            )
            .frame(maxWidth: 240)
            .fixedSize()
    }
}

private struct DockTipSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

private struct DockTipPlacement: ViewModifier {
    var target: CGRect
    var container: CGSize
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: DockTipSizeKey.self, value: proxy.size)
                }
            )
            .onPreferenceChange(DockTipSizeKey.self) { size = $0 }
            .opacity(size == .zero ? 0 : 1)
            .position(x: placedX, y: placedY)
    }

    private var placedX: CGFloat {
        let half = max(size.width, 1) / 2
        let minX = half + 8
        let maxX = max(container.width - half - 8, minX)
        return min(max(target.midX, minX), maxX)
    }

    private var placedY: CGFloat {
        let half = max(size.height, 1) / 2
        let above = target.minY - 8 - half
        if above - half >= 8 {
            return above
        }
        return target.maxY + 8 + half
    }
}

struct ScreenHeader<Trailing: View>: View {
    var title: String
    var onRefresh: (() -> Void)? = nil
    var refreshing: Bool = false
    var hint: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.colorScheme) private var scheme
    @AppStorage(FontSizeSettings.key) private var fontSizeRaw = FontSizeChoice.regular.rawValue

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(AppFonts.ui(.screenTitle, weight: .bold))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            Spacer()
            if let hint {
                Text(hint)
                    .font(AppFonts.ui(.sidebar, weight: .medium))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            }
            trailing()
            if let onRefresh {
                DockIconButton(name: .arrowsClockwise, help: "Refresh", filled: true, loading: refreshing, action: onRefresh)
                    .disabled(refreshing)
            }
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, onRefresh: (() -> Void)? = nil, refreshing: Bool = false, hint: String? = nil) {
        self.title = title
        self.onRefresh = onRefresh
        self.refreshing = refreshing
        self.hint = hint
        self.trailing = { EmptyView() }
    }
}

struct DockPrimaryButton: View {
    var title: String
    var icon: PhosphorName? = nil
    var iconWeight: PhosphorWeight = .fill
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    PhosphorIcon(
                        name: icon,
                        weight: iconWeight,
                        size: 16,
                        color: Theme.buttonLabel(kind: .primary, scheme: scheme)
                    )
                }
                Text(title)
                    .font(AppFonts.ui(.body, weight: .semibold))
            }
            .foregroundStyle(Theme.buttonLabel(kind: .primary, scheme: scheme))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.color("Primary Action", scheme: scheme))
            )
            .opacity(isEnabled ? 1 : 0.45)
            .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
    }
}

struct DockGhostButton: View {
    var title: String
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AppFonts.ui(.body, weight: .semibold))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .opacity(isEnabled ? 1 : 0.45)
                .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
    }
}

struct ScheduledRunIcon: View {
    var size: CGFloat = 12
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PhosphorIcon(name: .clock, size: size, color: Theme.color("Text Secondary", scheme: scheme))
            .frame(width: max(size, 18), height: max(size, 18))
            .alignmentGuide(.firstTextBaseline) { dimensions in
                dimensions[VerticalAlignment.center] + 4
            }
            .dockHitTarget()
            .dockTip("Triggered by a schedule")
            .accessibilityLabel("Triggered by a schedule")
    }
}

struct DockIconButton: View {
    var name: PhosphorName
    var help: String
    var filled: Bool = false
    var destructive: Bool = false
    var size: CGFloat = 32
    var loading: Bool = false
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Group {
                if loading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    PhosphorIcon(
                        name: name,
                        size: 18,
                        color: destructive
                            ? Theme.color("Error", scheme: scheme)
                            : (filled ? Theme.color("Text Primary", scheme: scheme) : Theme.color("Text Secondary", scheme: scheme))
                    )
                }
            }
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(filled ? Theme.color("Surface", scheme: scheme) : Color.clear)
            )
            .dockHitTarget()
            .dockPointer()
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .dockTip(help)
        .dockPointer()
        .accessibilityLabel(help)
    }
}

struct DockChip: View {
    var title: String
    var selected: Bool
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AppFonts.ui(.sidebar, weight: .medium))
                .foregroundStyle(selected ? Theme.buttonLabel(kind: .primary, scheme: scheme) : Theme.color("Text Primary", scheme: scheme))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selected ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Surface", scheme: scheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(selected ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
    }
}

struct DockSwitch: View {
    var isOn: Bool
    var action: (() -> Void)? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    switchBody
                }
                .buttonStyle(.plain)
                .dockPointer()
            } else {
                switchBody
            }
        }
        .accessibilityValue(isOn ? "On" : "Off")
    }

    private var switchBody: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Border", scheme: scheme))
                .frame(width: 38, height: 22)
            Circle()
                .fill(Color.white)
                .frame(width: 16, height: 16)
                .padding(3)
        }
        .dockHitTarget()
    }
}

struct DockToggleRow: View {
    var title: String
    var isOn: Bool
    var fontSize: FontSizeChoice = .regular
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                DockSwitch(isOn: isOn)
                Text(title)
                    .font(AppFonts.ui(.body, choice: fontSize))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

struct DockField<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content()
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: DockMetrics.fieldHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.color("Surface", scheme: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
            )
    }
}

struct DockLabel: View {
    var text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(AppFonts.ui(.caption, weight: .medium))
            .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
    }
}

struct DockSegment: View {
    var titles: [String]
    var selected: Int
    var disabled: Set<Int> = []
    var disabledTip: String = "Set Location in Settings"
    var onSelect: (Int) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                let on = selected == index
                let enabled = !disabled.contains(index)
                Button {
                    if enabled { onSelect(index) }
                } label: {
                    Text(title)
                        .font(AppFonts.ui(.sidebar, weight: .semibold))
                        .foregroundStyle(
                            on
                                ? Theme.buttonLabel(kind: .primary, scheme: scheme)
                                : Theme.color(enabled ? "Text Secondary" : "Disabled", scheme: scheme)
                        )
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(on ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Surface", scheme: scheme))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(on ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Border", scheme: scheme), lineWidth: 1)
                        )
                        .opacity(enabled ? 1 : 0.42)
                        .dockHitTarget()
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .dockPointer()
                .dockTip(enabled ? "" : disabledTip)
            }
        }
    }
}

struct DockDropdown<Selection: Hashable, Label: View>: View {
    var title: String
    @Binding var selection: Selection
    var options: [(Selection, String)]
    var searchable: Bool = false
    var searchPlaceholder: String = "Search"
    @ViewBuilder var label: () -> Label
    @State private var open = false
    @State private var query = ""
    @State private var highlight = 0
    @State private var triggerWidth: CGFloat = 220
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 8) {
                label()
                Spacer(minLength: 8)
                PhosphorIcon(name: .caretDown, size: 16, color: Theme.color("Text Secondary", scheme: scheme))
                    .padding(.trailing, 2)
            }
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: DockMetrics.fieldHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.color("Surface", scheme: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
            )
            .dockHitTarget()
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: DockDropdownWidthKey.self, value: proxy.size.width)
                }
            )
        }
        .buttonStyle(.plain)
        .dockPointer()
        .accessibilityLabel(title)
        .onPreferenceChange(DockDropdownWidthKey.self) { width in
            if width > 1 { triggerWidth = width }
        }
        .onChange(of: open) { _, isOpen in
            if isOpen {
                query = ""
                highlight = filtered.firstIndex(where: { $0.0 == selection }) ?? 0
            }
        }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                if searchable {
                    TextField(searchPlaceholder, text: $query)
                        .textFieldStyle(.plain)
                        .font(AppFonts.ui(.body))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .onChange(of: query) { _, _ in
                            highlight = 0
                        }
                        .onKeyPress(.upArrow) {
                            moveHighlight(-1)
                            return .handled
                        }
                        .onKeyPress(.downArrow) {
                            moveHighlight(1)
                            return .handled
                        }
                        .onKeyPress(.return) {
                            chooseHighlighted()
                            return .handled
                        }
                    Rectangle()
                        .fill(Theme.color("Border", scheme: scheme))
                        .frame(height: 1)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(filtered.enumerated()), id: \.offset) { index, option in
                                Button {
                                    selection = option.0
                                    open = false
                                } label: {
                                    Text(option.1)
                                        .font(AppFonts.ui(.body))
                                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(
                                            index == highlight || selection == option.0
                                                ? Theme.color("Surface Selected", scheme: scheme)
                                                : Color.clear
                                        )
                                        .dockHitTarget()
                                }
                                .buttonStyle(.plain)
                                .dockPointer()
                                .id(index)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .onChange(of: highlight) { _, index in
                        proxy.scrollTo(index, anchor: .center)
                    }
                }
            }
            .frame(width: max(triggerWidth, 220), alignment: .leading)
            .frame(maxHeight: 280)
            .background(Theme.color("Surface", scheme: scheme))
            .focusable()
            .onKeyPress(.upArrow) {
                moveHighlight(-1)
                return .handled
            }
            .onKeyPress(.downArrow) {
                moveHighlight(1)
                return .handled
            }
            .onKeyPress(.return) {
                chooseHighlighted()
                return .handled
            }
        }
    }

    private var filtered: [(Selection, String)] {
        guard searchable else { return options }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return options }
        return options.filter { $0.1.lowercased().replacingOccurrences(of: "_", with: " ").contains(needle) }
    }

    private func moveHighlight(_ delta: Int) {
        guard !filtered.isEmpty else { return }
        highlight = min(max(highlight + delta, 0), filtered.count - 1)
    }

    private func chooseHighlighted() {
        guard filtered.indices.contains(highlight) else { return }
        selection = filtered[highlight].0
        open = false
    }
}

private struct DockDropdownWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct DockLogo: View {
    var size: CGFloat = 28

    var body: some View {
        if let image = NSImage(contentsOfFile: logoPath) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.15))
                .frame(width: size, height: size)
        }
    }

    private var logoPath: String {
        Bundle.main.path(forResource: "SidebarLogo", ofType: "png")
            ?? Bundle.main.path(forResource: "AppIcon", ofType: "png")
            ?? ""
    }
}

struct DockTable<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Theme.color("Surface", scheme: scheme))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
        )
    }
}
