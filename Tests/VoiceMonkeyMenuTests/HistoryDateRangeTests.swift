import XCTest
@testable import VoiceMonkeyCore

final class HistoryDateRangeTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 1
        return calendar
    }()

    func testFirstClickSelectsASingleDay() {
        var range = HistoryDateRange()
        range.select(day(24), calendar: calendar)
        XCTAssertEqual(range.from, day(24))
        XCTAssertEqual(range.to, day(24))
        XCTAssertEqual(range.dayCount(calendar: calendar), 1)
        XCTAssertEqual(range.countLabel(calendar: calendar), "1 day selected")
        XCTAssertEqual(range.datesLabel(calendar: calendar), "24 Dec 2026")
    }

    func testSecondClickMakesARange() {
        var range = HistoryDateRange()
        range.select(day(24), calendar: calendar)
        range.select(day(30), calendar: calendar)
        XCTAssertEqual(range.from, day(24))
        XCTAssertEqual(range.to, day(30))
        XCTAssertEqual(range.dayCount(calendar: calendar), 7)
        XCTAssertEqual(range.countLabel(calendar: calendar), "7 days selected")
        XCTAssertEqual(range.datesLabel(calendar: calendar), "24 Dec 2026 - 30 Dec 2026")
    }

    func testSecondClickBeforeStartSwapsTheRange() {
        var range = HistoryDateRange()
        range.select(day(30), calendar: calendar)
        range.select(day(24), calendar: calendar)
        XCTAssertEqual(range.from, day(24))
        XCTAssertEqual(range.to, day(30))
    }

    func testThirdClickStartsANewSingleDay() {
        var range = HistoryDateRange()
        range.select(day(24), calendar: calendar)
        range.select(day(30), calendar: calendar)
        range.select(day(28), calendar: calendar)
        XCTAssertEqual(range.from, day(28))
        XCTAssertEqual(range.to, day(28))
        XCTAssertEqual(range.dayCount(calendar: calendar), 1)
    }

    func testDecemberGridStartsOnSundayAndMarksFutureDays() {
        let today = day(30)
        let cells = HistoryCalendarMonth.cells(for: day(1), today: today, calendar: calendar)
        XCTAssertEqual(HistoryCalendarMonth.weekdaySymbols, ["S", "M", "T", "W", "T", "F", "S"])
        XCTAssertEqual(cells.prefix(2).map(\.day), [nil, nil])
        XCTAssertEqual(cells[2].day, 1)
        XCTAssertEqual(cells.first(where: { $0.day == 31 })?.selectable, false)
        XCTAssertEqual(cells.first(where: { $0.day == 30 })?.isToday, true)
        XCTAssertEqual(cells.count % 7, 0)
    }

    func testMonthPickerListsShortMonthNamesAndBuildsAMonthDate() {
        XCTAssertEqual(
            HistoryCalendarMonth.monthSymbols,
            ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        )
        let december = HistoryCalendarMonth.date(year: 2026, month: 12, calendar: calendar)
        XCTAssertEqual(calendar.component(.year, from: december), 2026)
        XCTAssertEqual(calendar.component(.month, from: december), 12)
        XCTAssertEqual(HistoryCalendarMonth.year(of: december, calendar: calendar), 2026)
        XCTAssertEqual(HistoryCalendarMonth.monthNumber(of: december, calendar: calendar), 12)
    }

    func testMonthPickerBlocksMonthsAfterTodayAndAllowsEarlierMonths() {
        let today = day(30)
        XCTAssertTrue(HistoryCalendarMonth.canSelect(year: 2026, month: 12, today: today, calendar: calendar))
        XCTAssertTrue(HistoryCalendarMonth.canSelect(year: 2026, month: 11, today: today, calendar: calendar))
        XCTAssertFalse(HistoryCalendarMonth.canSelect(year: 2027, month: 1, today: today, calendar: calendar))
        XCTAssertFalse(HistoryCalendarMonth.canSelect(year: 2026, month: 13, today: today, calendar: calendar))
    }

    func testYearShiftMovesTheVisibleMonthByWholeYears() {
        let shifted = HistoryCalendarMonth.shiftYear(day(1), by: -1, calendar: calendar)
        XCTAssertEqual(calendar.component(.year, from: shifted), 2025)
        XCTAssertEqual(calendar.component(.month, from: shifted), 12)
    }

    private func day(_ value: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: value))!
    }
}
