import XCTest
@testable import VoiceMonkeyCore

final class PlaceQueryTests: XCTestCase {
    func testSavedPlaceDoesNotOpenTheMatchList() {
        XCTAssertFalse(PlaceQuery.shouldSearch(query: "London", selectedName: "London"))
    }

    func testEditedQueryOpensTheMatchList() {
        XCTAssertTrue(PlaceQuery.shouldSearch(query: "Lond", selectedName: "London"))
        XCTAssertTrue(PlaceQuery.shouldSearch(query: "London", selectedName: nil))
    }

    func testShortOrEmptyQueryDoesNotSearch() {
        XCTAssertFalse(PlaceQuery.shouldSearch(query: "", selectedName: "London"))
        XCTAssertFalse(PlaceQuery.shouldSearch(query: "L", selectedName: nil))
    }
}
