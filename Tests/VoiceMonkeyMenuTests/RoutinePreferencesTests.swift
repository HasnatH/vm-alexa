import XCTest
@testable import VoiceMonkeyCore

final class RoutinePreferencesTests: XCTestCase {
    func testEmptyNicknameUsesTheVoiceMonkeyName() {
        let preference = RoutinePreference(id: "a", nickname: "  ", visibleInMenu: true, order: 0)
        XCTAssertEqual(
            RoutinePreferences.displayName(voiceMonkeyName: "First plug", preference: preference),
            "First plug"
        )
    }

    func testNicknameReplacesTheVoiceMonkeyName() {
        let preference = RoutinePreference(id: "a", nickname: "Porch", visibleInMenu: true, order: 0)
        XCTAssertEqual(
            RoutinePreferences.displayName(voiceMonkeyName: "First plug", preference: preference),
            "Porch"
        )
    }

    func testLookupUsesTheCurrentNicknameInsteadOfAStoredVoiceMonkeyName() {
        let routines = [
            ManagedRoutine(id: "plug", voiceMonkeyName: "VM First Plug Fifteen Minutes", nickname: "1st Plug - 15 mins", visibleInMenu: true, order: 0)
        ]
        XCTAssertEqual(
            RoutinePreferences.displayName(
                routineId: "plug",
                storedName: "VM First Plug Fifteen Minutes",
                routines: routines
            ),
            "1st Plug - 15 mins"
        )
    }

    func testLookupFallsBackToTheVoiceMonkeyNameWhenNoNicknameIsSet() {
        let routines = [
            ManagedRoutine(id: "plug", voiceMonkeyName: "VM First Plug Fifteen Minutes", nickname: "  ", visibleInMenu: true, order: 0)
        ]
        XCTAssertEqual(
            RoutinePreferences.displayName(
                routineId: "plug",
                storedName: "Old stored name",
                routines: routines
            ),
            "VM First Plug Fifteen Minutes"
        )
    }

    func testLookupFallsBackToTheStoredNameWhenTheRoutineIsMissing() {
        XCTAssertEqual(
            RoutinePreferences.displayName(
                routineId: "missing",
                storedName: "VM First Plug Fifteen Minutes",
                routines: []
            ),
            "VM First Plug Fifteen Minutes"
        )
    }

    func testNewRoutineIsAppendedVisibleWithNoNickname() {
        let saved = [
            RoutinePreference(id: "b", nickname: "Lamp", visibleInMenu: false, order: 0)
        ]
        let fetched = [
            RoutineTrigger(id: "a", name: "Alpha"),
            RoutineTrigger(id: "b", name: "Beta")
        ]
        let applied = RoutinePreferences.applying(saved, to: fetched)
        XCTAssertEqual(applied.map(\.id), ["b", "a"])
        XCTAssertEqual(applied[0].nickname, "Lamp")
        XCTAssertFalse(applied[0].visibleInMenu)
        XCTAssertEqual(applied[1].nickname, "")
        XCTAssertTrue(applied[1].visibleInMenu)
        XCTAssertEqual(applied[1].order, 1)
    }

    func testRenameInVoiceMonkeyKeepsNicknameAndVisibility() {
        let saved = [
            RoutinePreference(id: "a", nickname: "Porch", visibleInMenu: false, order: 0)
        ]
        let applied = RoutinePreferences.applying(saved, to: [RoutineTrigger(id: "a", name: "Renamed")])
        XCTAssertEqual(applied[0].nickname, "Porch")
        XCTAssertFalse(applied[0].visibleInMenu)
    }

    func testDuplicateSavedIdsKeepTheFirstPreference() {
        let saved = [
            RoutinePreference(id: "a", nickname: "First", visibleInMenu: false, order: 0),
            RoutinePreference(id: "a", nickname: "Second", visibleInMenu: true, order: 1)
        ]
        let applied = RoutinePreferences.applying(saved, to: [RoutineTrigger(id: "a", name: "Alpha")])
        XCTAssertEqual(applied.count, 1)
        XCTAssertEqual(applied[0].nickname, "First")
        XCTAssertFalse(applied[0].visibleInMenu)
        XCTAssertEqual(applied[0].order, 0)
    }

    func testSaveAndLoadRoundTripPreservesNicknameVisibilityAndOrder() {
        let suiteName = "routine-prefs-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = [
            RoutinePreference(id: "b", nickname: "Lamp", visibleInMenu: false, order: 0),
            RoutinePreference(id: "a", nickname: "Porch", visibleInMenu: true, order: 1)
        ]
        RoutinePreferences.save(preferences, to: defaults)
        let loaded = RoutinePreferences.load(from: defaults)

        XCTAssertEqual(loaded, preferences)
        XCTAssertEqual(loaded.map(\.nickname), ["Lamp", "Porch"])
        XCTAssertEqual(loaded.map(\.visibleInMenu), [false, true])
        XCTAssertEqual(loaded.map(\.order), [0, 1])
    }
}
