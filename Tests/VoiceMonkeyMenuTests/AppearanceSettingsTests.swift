import XCTest
@testable import VoiceMonkeyCore

final class AppearanceSettingsTests: XCTestCase {
    func testAppearanceDefaultsToSystem() {
        let defaults = UserDefaults(suiteName: "appearance.tests.\(UUID().uuidString)")!
        XCTAssertEqual(AppearanceSettings(defaults: defaults).mode, .system)
    }

    func testAppearancePersistsDark() {
        let defaults = UserDefaults(suiteName: "appearance.tests.\(UUID().uuidString)")!
        var settings = AppearanceSettings(defaults: defaults)
        settings.mode = .dark
        XCTAssertEqual(AppearanceSettings(defaults: defaults).mode, .dark)
    }
}
