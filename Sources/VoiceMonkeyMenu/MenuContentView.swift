import AppKit
import SwiftUI
import VoiceMonkeyCore

struct MenuContentView: View {
    @ObservedObject var model: MenuModel
    var onOpenSettings: () -> Void
    var onOpenApp: () -> Void = {}
    var onOpenSchedules: () -> Void = {}
    var onSizeChange: (CGSize) -> Void = { _ in }
    var onRefreshSchedules: () -> Void = {}
    @State private var hoveredRoutineID: String?
    @State private var hoveredUpcomingID: String?
    @State private var settingsHovered = false
    @State private var openAppHovered = false
    @State private var quitHovered = false
    private var showUpcoming: Bool { MenuBarSettings().showUpcoming }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Routines")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                if model.isChecking {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, textInset)
            .padding(.top, 10)
            .padding(.bottom, 10)

            hairline

            VStack(alignment: .leading, spacing: 2) {
                content
                if let banner = model.banner {
                    Text(banner)
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, textInset)
                        .padding(.vertical, 4)
                }
                if let scheduleBanner = model.scheduleBanner {
                    Text(scheduleBanner)
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, textInset)
                        .padding(.vertical, 4)
                }
            }
            .padding(.vertical, 6)

            if showUpcoming {
                hairline

                upcomingSection

                hairline
            } else {
                hairline
            }

            VStack(alignment: .leading, spacing: 2) {
                actionRow("Open VM Alexa", hovered: openAppHovered) {
                    onOpenApp()
                }
                .onHover { openAppHovered = $0 }

                actionRow("Settings…", hovered: settingsHovered) {
                    onOpenSettings()
                }
                .onHover { settingsHovered = $0 }

                actionRow("Quit", hovered: quitHovered) {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q")
                .onHover { quitHovered = $0 }
            }
            .padding(.top, 4)
            .padding(.bottom, 2)
        }
        .padding(.horizontal, hoverOutset)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .frame(width: panelWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(WindowOpenReader {
            Task { await model.refreshVisibleSurfaces() }
        })
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: PanelSizeKey.self, value: proxy.size)
            }
        }
        .onPreferenceChange(PanelSizeKey.self) { size in
            guard size.width > 1, size.height > 1 else { return }
            onSizeChange(size)
        }
        .onAppear {
            Task { await model.refreshVisibleSurfaces() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Loading…")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, textInset)
            .padding(.vertical, 4)
        case .missingToken:
            VStack(alignment: .leading, spacing: 4) {
                Text("Enter your Voice Monkey token in Settings.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Link(
                    "https://app.voicemonkey.io/tokens",
                    destination: URL(string: "https://app.voicemonkey.io/tokens")!
                )
                .font(.body)
                .dockPointer()
            }
            .padding(.horizontal, textInset)
            .padding(.vertical, 4)
        case .failed(let message):
            Text(message)
                .font(.body)
                .foregroundStyle(Color(nsColor: .systemRed))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, textInset)
                .padding(.vertical, 4)
        case .ready:
            if model.rows.isEmpty {
                Text("No routine triggers on this account")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, textInset)
                    .padding(.vertical, 4)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.rows) { row in
                        routineButton(row)
                    }
                }
            }
        }
    }

    private func routineButton(_ row: RoutineRow) -> some View {
        let hovered = hoveredRoutineID == row.id
        return Button {
            Task { await model.trigger(id: row.id) }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let lastTriggered = row.lastTriggered {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(TriggerTimeFormat.lastTriggered(lastTriggered))
                        if row.lastTriggeredBySchedule {
                            Image(systemName: "clock")
                                .accessibilityLabel("Scheduled")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                if let nextRun = row.nextRun {
                    Text(TriggerTimeFormat.next(nextRun))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let label = statusLabel(row.status) {
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(statusColor(row.status))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, textInset)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: hoverRadius, style: .continuous)
                    .fill(hovered ? hoverFill : .clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: hoverRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(row.status == .triggering)
        .dockPointer()
        .onHover { isHovering in
            if isHovering {
                hoveredRoutineID = row.id
            } else if hoveredRoutineID == row.id {
                hoveredRoutineID = nil
            }
        }
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Upcoming")
                .font(.headline)
                .foregroundStyle(.primary)
                .padding(.horizontal, textInset)
                .padding(.top, 8)
                .padding(.bottom, 6)
            if model.menuUpcoming.isEmpty {
                Text("No upcoming runs")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, textInset)
                    .padding(.vertical, 4)
            } else {
                ForEach(model.menuUpcoming) { run in
                    upcomingRow(run)
                }
            }
        }
        .padding(.bottom, 6)
    }

    private func upcomingRow(_ run: UpcomingRun) -> some View {
        let hovered = hoveredUpcomingID == run.id
        return Button {
            onOpenSchedules()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(RoutinePreferences.displayName(
                    routineId: run.routineId,
                    storedName: run.routineName,
                    routines: model.managedRoutines
                ))
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(TriggerTimeFormat.stamp(run.at))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, textInset)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: hoverRadius, style: .continuous)
                    .fill(hovered ? hoverFill : .clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: hoverRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .dockPointer()
        .onHover { isHovering in
            if isHovering {
                hoveredUpcomingID = run.id
            } else if hoveredUpcomingID == run.id {
                hoveredUpcomingID = nil
            }
        }
    }

    private func actionRow(_ title: String, hovered: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
                .padding(.horizontal, textInset)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: hoverRadius, style: .continuous)
                        .fill(hovered ? hoverFill : .clear)
                }
                .contentShape(RoundedRectangle(cornerRadius: hoverRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .dockPointer()
    }

    private var panelWidth: CGFloat { 306 }
    private var hoverOutset: CGFloat { 6 }
    private var textInset: CGFloat { 8 }
    private var hoverRadius: CGFloat { 8 }

    private var hoverFill: Color {
        Color.primary.opacity(0.12)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.16))
            .frame(height: 1 / (NSScreen.main?.backingScaleFactor ?? 2))
            .padding(.horizontal, textInset)
    }

    private func statusLabel(_ status: RoutineStatus) -> String? {
        switch status {
        case .idle:
            return nil
        case .triggering:
            return "Triggering…"
        case .success(let text), .failure(let text):
            return text
        }
    }

    private struct PanelSizeKey: PreferenceKey {
        static var defaultValue: CGSize = .zero
        static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
            let next = nextValue()
            if next.width > 1, next.height > 1 {
                value = next
            }
        }
    }

    private func statusColor(_ status: RoutineStatus) -> Color {
        switch status {
        case .success:
            return Color(nsColor: .systemGreen)
        case .failure:
            return Color(nsColor: .systemRed)
        case .idle, .triggering:
            return .secondary
        }
    }
}
