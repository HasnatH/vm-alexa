import Foundation

public enum AppearanceMode: String, Sendable {
    case system
    case light
    case dark
}

public struct AppearanceSettings {
    public static let key = "appearanceMode"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var mode: AppearanceMode {
        get { AppearanceMode(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Self.key) }
    }
}
