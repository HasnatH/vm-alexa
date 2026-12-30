import XCTest
@testable import VoiceMonkeyCore

final class ScheduleNotificationTests: XCTestCase {
    func testManualHistoryDoesNotCreateANotification() {
        let rows = [
            HistoryRow(id: "1", routineId: "plug", routineName: "Plug", at: Date(), result: "Sent to Alexa", scheduled: false)
        ]
        XCTAssertTrue(ScheduleNotifications.unseenRuns(from: rows, alreadyNotified: []).isEmpty)
    }

    func testAScheduledRunIsReturnedOnce() {
        let row = HistoryRow(id: "run-1", routineId: "plug", routineName: "Plug", at: Date(), result: "Sent to Alexa", scheduled: true)
        XCTAssertEqual(ScheduleNotifications.unseenRuns(from: [row], alreadyNotified: []).map(\.id), ["run-1"])
        XCTAssertTrue(ScheduleNotifications.unseenRuns(from: [row], alreadyNotified: ["run-1"]).isEmpty)
    }

    func testFirstSeedMarksExistingRunsWithoutTreatingThemAsUnseen() {
        let defaults = UserDefaults(suiteName: "notify.tests.\(UUID().uuidString)")!
        let row = HistoryRow(id: "run-1", routineId: "plug", routineName: "Plug", at: Date(), result: "Sent to Alexa", scheduled: true)
        ScheduleNotifications.seedIfNeeded(history: [row], defaults: defaults)
        let stored = Set(defaults.stringArray(forKey: "notifiedScheduleRuns") ?? [])
        XCTAssertEqual(stored, ["run-1"])
        XCTAssertTrue(ScheduleNotifications.unseenRuns(from: [row], alreadyNotified: stored).isEmpty)
    }

    func testTrimKeepsOnlyIdsStillInHistory() {
        let defaults = UserDefaults(suiteName: "notify.tests.\(UUID().uuidString)")!
        defaults.set(["run-1", "run-old"], forKey: "notifiedScheduleRuns")
        let row = HistoryRow(id: "run-1", routineId: "plug", routineName: "Plug", at: Date(), result: "Sent to Alexa", scheduled: true)
        ScheduleNotifications.trim(history: [row], defaults: defaults)
        XCTAssertEqual(Set(defaults.stringArray(forKey: "notifiedScheduleRuns") ?? []), ["run-1"])
    }
}
