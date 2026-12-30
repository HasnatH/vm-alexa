import XCTest
@testable import VoiceMonkeyCore

final class ScheduleDisplayTests: XCTestCase {
    func testRepeatTextUsesFriendlyLabels() {
        XCTAssertEqual(ScheduleRepeatText.label(days: []), "Once")
        XCTAssertEqual(ScheduleRepeatText.label(days: ["mon", "tue", "wed", "thu", "fri"]), "Weekdays")
        XCTAssertEqual(ScheduleRepeatText.label(days: ["sat", "sun"]), "Weekends")
        XCTAssertEqual(ScheduleRepeatText.label(days: ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]), "Every day")
        XCTAssertEqual(ScheduleRepeatText.label(days: ["mon", "wed", "fri"]), "Mon Wed Fri")
        XCTAssertEqual(ScheduleRepeatText.label(days: ["tue", "wed", "thu", "sat"]), "Tue Wed Thu Sat")
        XCTAssertEqual(
            ScheduleRepeatText.label(days: ["sun", "tue", "wed", "thu", "fri", "sat"]),
            "Every day except Mon"
        )
    }

    func testSunriseRepeatText() {
        XCTAssertEqual(ScheduleRepeatText.label(days: [], kind: .sunrise), "Sunrise")
        XCTAssertEqual(
            ScheduleRepeatText.label(days: ["mon", "tue", "wed", "thu", "fri"], kind: .sunrise),
            "Sunrise · Weekdays"
        )
        XCTAssertEqual(ScheduleRepeatText.label(days: [], kind: .sunset), "Sunset")
    }

    func testRepeatsWithoutADayIsRejected() {
        XCTAssertEqual(
            ScheduleEditorValidation.message(repeats: true, days: [], kind: .clock, place: "Manchester"),
            "Choose at least one day"
        )
    }

    func testSunScheduleWithoutAPlaceIsRejected() {
        XCTAssertEqual(
            ScheduleEditorValidation.message(repeats: false, days: [], kind: .sunrise, place: nil),
            "Could not find that place"
        )
    }

    func testSunScheduleWithoutCoordinatesIsRejected() {
        XCTAssertEqual(
            ScheduleEditorValidation.message(
                repeats: false,
                days: [],
                kind: .sunrise,
                place: "London",
                latitude: nil,
                longitude: nil
            ),
            "Could not find that place"
        )
    }
}
