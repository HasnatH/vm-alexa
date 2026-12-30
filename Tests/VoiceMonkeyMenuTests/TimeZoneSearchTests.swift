import XCTest
@testable import VoiceMonkeyCore

final class TimeZoneSearchTests: XCTestCase {
    func testEmptyQueryKeepsTheFullList() {
        let zones = ["Europe/London", "America/New_York"]
        XCTAssertEqual(TimeZoneSearch.matches("", in: zones), zones)
    }

    func testSearchMatchesCityAndIdentifier() {
        let zones = ["Europe/London", "America/New_York", "Pacific/Auckland"]
        XCTAssertEqual(TimeZoneSearch.matches("london", in: zones), ["Europe/London"])
        XCTAssertEqual(TimeZoneSearch.matches("new york", in: zones), ["America/New_York"])
        XCTAssertEqual(TimeZoneSearch.matches("pacific", in: zones), ["Pacific/Auckland"])
    }
}
