import XCTest
@testable import VoiceMonkeyCore

final class HistoryFilterTests: XCTestCase {
    func testFilterThenLatestFifty() {
        let rows = (0..<60).map { index in
            HistoryRow(
                id: "\(index)",
                routineId: index < 55 ? "keep" : "other",
                routineName: "R",
                at: Date(timeIntervalSince1970: TimeInterval(index)),
                result: "Sent to Alexa",
                scheduled: false
            )
        }.reversed()
        let filtered = HistoryFilter.rows(Array(rows), routineId: "keep")
        XCTAssertEqual(filtered.count, 50)
        XCTAssertTrue(filtered.allSatisfy { $0.routineId == "keep" })
        XCTAssertEqual(filtered.first?.id, "54")
    }

    func testAllKeepsLatestFifty() {
        let rows = (0..<60).map { index in
            HistoryRow(
                id: "\(index)",
                routineId: "r",
                routineName: "R",
                at: Date(timeIntervalSince1970: TimeInterval(index)),
                result: "Sent to Alexa",
                scheduled: false
            )
        }.reversed()
        XCTAssertEqual(HistoryFilter.rows(Array(rows), routineId: nil).count, 50)
    }

    func testDateRangeFiltersBeforeLatestFifty() {
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!
        let next = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30))!
        let later = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31))!
        let rows = [
            HistoryRow(id: "a", routineId: "keep", routineName: "R", at: later, result: "Sent to Alexa", scheduled: false),
            HistoryRow(id: "b", routineId: "keep", routineName: "R", at: next, result: "Sent to Alexa", scheduled: false),
            HistoryRow(id: "c", routineId: "other", routineName: "R", at: day, result: "Sent to Alexa", scheduled: false),
            HistoryRow(id: "d", routineId: "keep", routineName: "R", at: day, result: "Sent to Alexa", scheduled: false),
        ]
        let filtered = HistoryFilter.rows(rows, routineId: "keep", from: day, to: next, calendar: calendar)
        XCTAssertEqual(filtered.map(\.id), ["b", "d"])
    }
}
