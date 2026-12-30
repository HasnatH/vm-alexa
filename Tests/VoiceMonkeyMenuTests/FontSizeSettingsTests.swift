import XCTest
@testable import VoiceMonkeyCore

final class FontSizeSettingsTests: XCTestCase {
    func testFontSizeDefaultsToRegular() {
        let defaults = UserDefaults(suiteName: "fontsize.tests.\(UUID().uuidString)")!
        XCTAssertEqual(FontSizeSettings(defaults: defaults).choice, .regular)
    }

    func testFontSizePersistsLarge() {
        let defaults = UserDefaults(suiteName: "fontsize.tests.\(UUID().uuidString)")!
        var settings = FontSizeSettings(defaults: defaults)
        settings.choice = .large
        XCTAssertEqual(FontSizeSettings(defaults: defaults).choice, .large)
    }
}
