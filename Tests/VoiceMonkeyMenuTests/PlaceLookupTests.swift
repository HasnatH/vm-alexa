import XCTest
@testable import VoiceMonkeyCore

final class PlaceLookupTests: XCTestCase {
    func testPlaceLookupReadsTheFirstGeocodingResult() async throws {
        let lookup = PlaceLookup(transport: RecordingTransport { request in
            XCTAssertEqual(
                request.url?.absoluteString,
                "https://geocoding-api.open-meteo.com/v1/search?name=Manchester&count=8"
            )
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            return HTTPResponse(status: 200, data: Data("""
            {"results":[{"name":"Manchester","latitude":53.4808,"longitude":-2.2426,"timezone":"Europe/London"}]}
            """.utf8))
        })
        let place = try await lookup.search(name: "Manchester")
        XCTAssertEqual(place, PlaceMatch(name: "Manchester", latitude: 53.4808, longitude: -2.2426, timeZone: "Europe/London"))
    }

    func testEmptyGeocodingResultReturnsNil() async throws {
        let lookup = PlaceLookup(transport: RecordingTransport { _ in
            HTTPResponse(status: 200, data: Data(#"{"results":[]}"#.utf8))
        })
        let place = try await lookup.search(name: "Nowhere")
        XCTAssertNil(place)
    }

    func testSearchMatchesReturnsSeveralPlaces() async throws {
        let lookup = PlaceLookup(transport: RecordingTransport { request in
            XCTAssertEqual(
                request.url?.absoluteString,
                "https://geocoding-api.open-meteo.com/v1/search?name=London&count=8"
            )
            return HTTPResponse(status: 200, data: Data("""
            {"results":[
              {"name":"London","latitude":51.5,"longitude":-0.12,"timezone":"Europe/London","admin1":"England","country":"United Kingdom"},
              {"name":"London","latitude":42.98,"longitude":-81.25,"timezone":"America/Toronto","admin1":"Ontario","country":"Canada"}
            ]}
            """.utf8))
        })
        let matches = try await lookup.searchMatches(name: "London")
        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches[0].region, "England, United Kingdom")
        XCTAssertEqual(matches[1].timeZone, "America/Toronto")
    }
}
