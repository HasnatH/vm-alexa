import XCTest
@testable import VoiceMonkeyCore

final class ScheduleSettingsTests: XCTestCase {
    func testDefaultScheduleAddressIsEmptyUntilTheUserSavesOne() {
        XCTAssertEqual(ScheduleSettings.defaultAddress, "")
    }
}
