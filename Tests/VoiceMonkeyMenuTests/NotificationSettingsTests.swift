import XCTest
@testable import VoiceMonkeyCore

final class NotificationSettingsTests: XCTestCase {
    func testNotificationsDefaultToEnabled() {
        let defaults = UserDefaults(suiteName: "notify-settings.tests.\(UUID().uuidString)")!
        XCTAssertTrue(NotificationSettings(defaults: defaults).enabled)
    }

    func testNotificationsCanBeTurnedOff() {
        let defaults = UserDefaults(suiteName: "notify-settings.tests.\(UUID().uuidString)")!
        var settings = NotificationSettings(defaults: defaults)
        settings.enabled = false
        XCTAssertFalse(NotificationSettings(defaults: defaults).enabled)
    }
}
