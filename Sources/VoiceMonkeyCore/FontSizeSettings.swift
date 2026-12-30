import Foundation

public struct FontSizeSettings {
    public static let key = "fontSizeChoice"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var choice: FontSizeChoice {
        get { FontSizeChoice(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .regular }
        set { defaults.set(newValue.rawValue, forKey: Self.key) }
    }
}
