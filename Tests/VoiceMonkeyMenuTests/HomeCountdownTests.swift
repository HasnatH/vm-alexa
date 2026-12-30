import XCTest
@testable import VoiceMonkeyCore

final class HomeCountdownTests: XCTestCase {
    func testCountdownFormats() {
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(HomeCountdown.label(until: now.addingTimeInterval(2 * 24 * 3600), now: now), "2 days")
        XCTAssertEqual(HomeCountdown.label(until: now.addingTimeInterval(24 * 3600), now: now), "1 day")
        XCTAssertEqual(HomeCountdown.label(until: now.addingTimeInterval(6 * 3600), now: now), "06:00:00")
        XCTAssertEqual(HomeCountdown.label(until: now.addingTimeInterval(28 * 60), now: now), "00:28:00")
        XCTAssertEqual(HomeCountdown.label(until: now.addingTimeInterval(52), now: now), "00:00:52")
    }
}
