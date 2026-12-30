import Foundation

public enum AppSection: String, CaseIterable, Sendable {
    case home
    case routines
    case schedules
    case history
    case settings

    public var title: String {
        switch self {
        case .home: return "Home"
        case .routines: return "Routines"
        case .schedules: return "Schedules"
        case .history: return "History"
        case .settings: return "Settings"
        }
    }
}
