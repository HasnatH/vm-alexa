import Foundation
import VoiceMonkeyCore

enum SettingsPane: String, CaseIterable, Identifiable {
    case account
    case location
    case menuBar
    case notifications
    case appearance
    case disclaimer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .account: return "Account"
        case .location: return "Location"
        case .menuBar: return "Menu Bar"
        case .notifications: return "Notifications"
        case .appearance: return "Appearance"
        case .disclaimer: return "Disclaimer"
        }
    }

    var icon: PhosphorName {
        switch self {
        case .account: return .key
        case .location: return .mapPin
        case .menuBar: return .monitor
        case .notifications: return .bell
        case .appearance: return .circleHalf
        case .disclaimer: return .info
        }
    }
}

@MainActor
final class AppPresentation: ObservableObject {
    @Published var section: AppSection = .home
    @Published var creatingSchedule = false
    @Published var editingSchedule: ScheduleRecord?
    @Published var scheduleMessage: String?
    @Published var settingsPane: SettingsPane
    @Published var fontSizeChoice: FontSizeChoice

    init(defaults: UserDefaults = .standard) {
        let saved = defaults.string(forKey: "settingsPane") ?? SettingsPane.account.rawValue
        settingsPane = SettingsPane(rawValue: saved) ?? .account
        fontSizeChoice = FontSizeSettings(defaults: defaults).choice
    }

    func openNewSchedule() {
        section = .schedules
        editingSchedule = nil
        creatingSchedule = true
    }

    func openSettings(_ pane: SettingsPane? = nil) {
        if let pane {
            saveSettingsPane(pane)
        }
        section = .settings
    }

    func saveSettingsPane(_ pane: SettingsPane, defaults: UserDefaults = .standard) {
        settingsPane = pane
        defaults.set(pane.rawValue, forKey: "settingsPane")
    }

    func saveFontSize(_ choice: FontSizeChoice, defaults: UserDefaults = .standard) {
        fontSizeChoice = choice
        var settings = FontSizeSettings(defaults: defaults)
        settings.choice = choice
    }
}
