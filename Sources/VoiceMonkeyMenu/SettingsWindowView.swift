import AppKit
import SwiftUI
import UserNotifications
import VoiceMonkeyCore

struct SettingsWindowView: View {
    @ObservedObject var model: MenuModel
    @ObservedObject var presentation: AppPresentation
    var onMenuBarChange: () -> Void
    var onAppearanceChange: (AppearanceMode) -> Void
    @State private var showMenuBar = MenuBarSettings().showMenuBar
    @State private var showUpcoming = MenuBarSettings().showUpcoming
    @State private var appearance = AppearanceSettings().mode
    @State private var notificationsEnabled = NotificationSettings().enabled
    @State private var authorization: UNAuthorizationStatus = .notDetermined
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        paneContent
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.color("Background", scheme: scheme))
            .task {
                await refreshAuthorization()
            }
    }

    @ViewBuilder
    private var paneContent: some View {
        switch presentation.settingsPane {
        case .account:
            accountPane
        case .location:
            LocationSettingsView()
        case .menuBar:
            menuBarPane
        case .notifications:
            notificationsPane
        case .appearance:
            appearancePane
        case .disclaimer:
            disclaimerPane
        }
    }

    private var accountPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Account")
                    .font(AppFonts.ui(.screenTitle, weight: .bold, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                Text("The token is stored in the login Keychain and is used only for this Mac.")
                    .font(AppFonts.ui(.sidebar, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                    .padding(.bottom, 14)
                TokenSettingsView(model: model) {
                    Task { await model.refreshVisibleSurfaces() }
                }
            }
            .padding(.horizontal, DockMetrics.settingsPaddingX)
            .padding(.vertical, DockMetrics.mainPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private var menuBarPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingsTitle("Menu Bar", intro: "These choices apply to the menu bar panel.")
            settingsGroup("Menu bar") {
                DockToggleRow(title: "Show menu bar", isOn: showMenuBar, fontSize: presentation.fontSizeChoice) {
                    showMenuBar.toggle()
                    var settings = MenuBarSettings()
                    settings.showMenuBar = showMenuBar
                    onMenuBarChange()
                }
                DockToggleRow(title: "Show Upcoming", isOn: showUpcoming, fontSize: presentation.fontSizeChoice) {
                    showUpcoming.toggle()
                    var settings = MenuBarSettings()
                    settings.showUpcoming = showUpcoming
                }
            }
            settingsGroup("Show in menu") {
                ForEach(model.managedRoutines) { routine in
                    DockToggleRow(
                        title: RoutinePreferences.displayName(
                            routineId: routine.id,
                            storedName: routine.voiceMonkeyName,
                            routines: model.managedRoutines
                        ),
                        isOn: routine.visibleInMenu,
                        fontSize: presentation.fontSizeChoice
                    ) {
                        toggleVisible(routine.id)
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, DockMetrics.settingsPaddingX)
        .padding(.vertical, DockMetrics.mainPadding)
        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
    }

    private var notificationsPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingsTitle("Notifications", intro: "VM Alexa can notify you when a scheduled run finishes.")
            switch authorization {
            case .notDetermined:
                DockPrimaryButton(title: "Allow Notifications") {
                    Task {
                        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                        await refreshAuthorization()
                    }
                }
            case .denied:
                Text("Notifications are off in System Settings")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    .padding(.bottom, 12)
                DockGhostButton(title: "Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
            default:
                DockToggleRow(title: "Enable notifications", isOn: notificationsEnabled, fontSize: presentation.fontSizeChoice) {
                    notificationsEnabled.toggle()
                    var settings = NotificationSettings()
                    settings.enabled = notificationsEnabled
                }
            }
            Spacer()
        }
        .padding(.horizontal, DockMetrics.settingsPaddingX)
        .padding(.vertical, DockMetrics.mainPadding)
    }

    private var disclaimerPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingsTitle(
                "Disclaimer",
                intro: "VM Alexa is unofficial and is not affiliated with Amazon or Voice Monkey."
            )
            Spacer()
        }
        .padding(.horizontal, DockMetrics.settingsPaddingX)
        .padding(.vertical, DockMetrics.mainPadding)
    }

    private var appearancePane: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingsTitle("Appearance", intro: "These choices apply to the Dock window. The menu bar panel stays on Regular.")
            settingsGroup("Theme") {
                HStack(spacing: 8) {
                    DockChip(title: "System", selected: appearance == .system) { setAppearance(.system) }
                    DockChip(title: "Light", selected: appearance == .light) { setAppearance(.light) }
                    DockChip(title: "Dark", selected: appearance == .dark) { setAppearance(.dark) }
                }
            }
            settingsGroup("Font size") {
                HStack(spacing: 8) {
                    DockChip(title: "Small", selected: presentation.fontSizeChoice == .small) { presentation.saveFontSize(.small) }
                    DockChip(title: "Regular", selected: presentation.fontSizeChoice == .regular) { presentation.saveFontSize(.regular) }
                    DockChip(title: "Large", selected: presentation.fontSizeChoice == .large) { presentation.saveFontSize(.large) }
                }
            }
            settingsGroup("Preview") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(previewName)
                        .font(AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    Text(previewCaption)
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.color("Surface", scheme: scheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
            }
            Spacer()
        }
        .padding(.horizontal, DockMetrics.settingsPaddingX)
        .padding(.vertical, DockMetrics.mainPadding)
    }

    private func settingsTitle(_ title: String, intro: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(AppFonts.ui(.screenTitle, weight: .bold, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            Text(intro)
                .font(AppFonts.ui(.sidebar, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
        }
        .padding(.bottom, 22)
    }

    private func settingsGroup<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            content()
        }
        .padding(.bottom, 22)
    }

    private var previewName: String {
        if let routine = model.managedRoutines.first {
            return RoutinePreferences.displayName(
                routineId: routine.id,
                storedName: routine.voiceMonkeyName,
                routines: model.managedRoutines
            )
        }
        return "1st Plug - 15 mins"
    }

    private var previewCaption: String {
        if let row = model.dockRows.first, let last = row.lastTriggered {
            return "Last triggered: \(TriggerTimeFormat.stamp(last))"
        }
        return "Last triggered: 30th Dec 2026 02:47"
    }

    private func setAppearance(_ mode: AppearanceMode) {
        appearance = mode
        var settings = AppearanceSettings()
        settings.mode = mode
        onAppearanceChange(mode)
    }

    private func toggleVisible(_ id: String) {
        var routines = model.managedRoutines
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].visibleInMenu.toggle()
        model.saveRoutinePreferences(routines)
    }

    private func refreshAuthorization() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorization = settings.authorizationStatus
    }
}
