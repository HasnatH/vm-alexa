import AppKit
import SwiftUI
import VoiceMonkeyCore

struct AppShellView: View {
    @ObservedObject var model: MenuModel
    @ObservedObject var presentation: AppPresentation
    var onMenuBarChange: () -> Void
    var onAppearanceChange: (AppearanceMode) -> Void
    @State private var railHovered = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            if presentation.section == .settings {
                settingsLayout
            } else {
                sidebar(expanded: true, overlay: false)
                    .frame(width: DockMetrics.sidebar)
                detail
            }
        }
        .background(Theme.color("Background", scheme: scheme))
        .dockTipHost()
        .task {
            await model.refreshVisibleSurfaces()
        }
        .sheet(isPresented: $presentation.creatingSchedule) {
            ScheduleEditorView(model: model, existing: nil) { saved in
                if saved { presentation.scheduleMessage = "Schedule saved" }
                presentation.creatingSchedule = false
            }
        }
        .sheet(item: $presentation.editingSchedule) { schedule in
            ScheduleEditorView(model: model, existing: schedule) { saved in
                if saved { presentation.scheduleMessage = "Schedule saved" }
                presentation.editingSchedule = nil
            }
        }
        .onAppear {
            NSApp.mainWindow?.title = "VM Alexa"
        }
    }

    private var settingsLayout: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                Color.clear.frame(width: DockMetrics.rail)
                settingsSubmenu
                    .frame(width: DockMetrics.submenu)
                detail
            }
            sidebar(expanded: railHovered, overlay: true)
                .frame(width: railHovered ? DockMetrics.sidebar : DockMetrics.rail)
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.16)) {
                        railHovered = hovering
                    }
                }
        }
    }

    private func sidebar(expanded: Bool, overlay: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                presentation.section = .home
            } label: {
                HStack(spacing: 10) {
                    DockLogo(size: 36)
                    if expanded {
                        Text("VM Alexa")
                            .font(AppFonts.ui(.homeHeader, weight: .bold, choice: presentation.fontSizeChoice))
                            .foregroundStyle(Theme.sidebarText(selected: true, scheme: scheme))
                            .lineLimit(1)
                    }
                }
                .frame(height: 36)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: expanded ? .leading : .center)
                .dockHitTarget()
            }
            .buttonStyle(.plain)
            .dockPointer()
            .padding(.top, 4)
            .padding(.bottom, 16)
            .accessibilityLabel("VM Alexa")

            ForEach(AppSection.allCases, id: \.self) { section in
                sidebarItem(section, expanded: expanded)
            }
            Spacer()
            if expanded {
                Text("Unofficial. Not affiliated with Amazon or Voice Monkey.")
                    .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 4)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.color("Sidebar", scheme: scheme))
        .shadow(color: overlay && expanded ? .black.opacity(0.35) : .clear, radius: 14, x: 6)
    }

    private func sidebarItem(_ section: AppSection, expanded: Bool) -> some View {
        let selected = presentation.section == section
        return Button {
            presentation.section = section
        } label: {
            HStack(spacing: 10) {
                PhosphorIcon(
                    name: icon(for: section),
                    fill: selected,
                    size: 18,
                    color: Theme.sidebarText(selected: selected, scheme: scheme)
                )
                if expanded {
                    Text(section.title)
                        .font(AppFonts.ui(.sidebar, weight: .medium, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.sidebarText(selected: selected, scheme: scheme))
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, expanded ? 10 : 8)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: expanded ? .leading : .center)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Theme.sidebarSelected(scheme: scheme) : Color.clear)
            )
            .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
        .dockTip(expanded ? "" : section.title)
    }

    private var settingsSubmenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SettingsPane.allCases) { pane in
                let selected = presentation.settingsPane == pane
                Button {
                    presentation.saveSettingsPane(pane)
                } label: {
                    HStack(spacing: 10) {
                        PhosphorIcon(
                            name: pane.icon,
                            fill: selected,
                            size: 18,
                            color: selected
                                ? Theme.color("Text Primary", scheme: scheme)
                                : Theme.color("Text Secondary", scheme: scheme)
                        )
                        Text(pane.title)
                            .font(AppFonts.ui(.sidebar, weight: .medium, choice: presentation.fontSizeChoice))
                            .foregroundStyle(
                                selected
                                    ? Theme.color("Text Primary", scheme: scheme)
                                    : Theme.color("Text Secondary", scheme: scheme)
                            )
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? Theme.color("Surface Selected", scheme: scheme) : Color.clear)
                    )
                    .dockHitTarget()
                }
                .buttonStyle(.plain)
                .dockPointer()
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 64)
        .padding(.bottom, 16)
        .background(Theme.color("Sidebar", scheme: scheme))
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Theme.color("Border", scheme: scheme))
                .frame(width: 1)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch presentation.section {
        case .home:
            HomeView(model: model, presentation: presentation)
        case .routines:
            RoutinesView(model: model, presentation: presentation)
        case .schedules:
            SchedulesView(model: model, presentation: presentation)
        case .history:
            HistoryView(model: model, presentation: presentation)
        case .settings:
            SettingsWindowView(
                model: model,
                presentation: presentation,
                onMenuBarChange: onMenuBarChange,
                onAppearanceChange: onAppearanceChange
            )
        }
    }

    private func icon(for section: AppSection) -> PhosphorName {
        switch section {
        case .home: return .house
        case .routines: return .list
        case .schedules: return .calendarBlank
        case .history: return .clockCounterClockwise
        case .settings: return .gearSix
        }
    }
}
