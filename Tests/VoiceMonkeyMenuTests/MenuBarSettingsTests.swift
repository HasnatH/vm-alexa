import XCTest
@testable import VoiceMonkeyCore

final class MenuBarSettingsTests: XCTestCase {
    func testMenuBarDefaultsShowTheExtraAndUpcoming() {
        let defaults = UserDefaults(suiteName: "menubar.tests.\(UUID().uuidString)")!
        let settings = MenuBarSettings(defaults: defaults)
        XCTAssertTrue(settings.showMenuBar)
        XCTAssertTrue(settings.showUpcoming)
    }

    func testSectionTitlesMatchTheSidebar() {
        XCTAssertEqual(AppSection.allCases.map(\.title), ["Home", "Routines", "Schedules", "History", "Settings"])
    }
}
