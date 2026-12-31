import XCTest
@testable import VoiceMonkeyCore

final class ScheduleSettingsTests: XCTestCase {
    func testDefaultScheduleAddressIsEmptyUntilTheUserSavesOne() {
        XCTAssertEqual(ScheduleSettings.defaultAddress, "")
    }

    func testResetRemovesTheAddressAndSecret() throws {
        let defaults = UserDefaults(suiteName: "schedule-settings-\(UUID().uuidString)")!
        let secrets = MemoryTokenStore("schedule-secret")
        let settings = ScheduleSettings(defaults: defaults, secrets: secrets)
        try settings.save(address: "https://scheduler.example.test", secret: "schedule-secret")
        XCTAssertTrue(settings.isConfigured())

        try settings.reset()

        XCTAssertEqual(settings.address(), "")
        XCTAssertEqual(settings.secret(), "")
        XCTAssertFalse(settings.isConfigured())
        XCTAssertNil(secrets.load())
        XCTAssertNil(defaults.string(forKey: ScheduleSettings.addressKey))
    }
}
