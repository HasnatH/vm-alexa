import Foundation

public struct MenuBarSettings {
    public static let showMenuBarKey = "showMenuBar"
    public static let showUpcomingKey = "showUpcoming"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var showMenuBar: Bool {
        get { defaults.object(forKey: Self.showMenuBarKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.showMenuBarKey) }
    }

    public var showUpcoming: Bool {
        get { defaults.object(forKey: Self.showUpcomingKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.showUpcomingKey) }
    }
}
