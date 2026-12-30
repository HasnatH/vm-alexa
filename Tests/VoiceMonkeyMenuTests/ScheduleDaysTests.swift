import XCTest
@testable import VoiceMonkeyCore

final class ScheduleDaysTests: XCTestCase {
    func testEditorOrderStartsOnMondayAndEndsOnSunday() {
        XCTAssertEqual(ScheduleDays.editorOrder, ["mon", "tue", "wed", "thu", "fri", "sat", "sun"])
        XCTAssertEqual(ScheduleDays.weekdays, ["mon", "tue", "wed", "thu", "fri"])
        XCTAssertEqual(ScheduleDays.weekends, ["sat", "sun"])
        XCTAssertEqual(Set(ScheduleDays.everyDay), Set(ScheduleDays.editorOrder))
    }
}
