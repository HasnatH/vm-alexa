import XCTest
@testable import VoiceMonkeyCore

final class LocationSettingsTests: XCTestCase {
    func testLocationDefaultsUnset() {
        let defaults = UserDefaults(suiteName: "location.tests.\(UUID().uuidString)")!
        XCTAssertFalse(LocationSettings(defaults: defaults).isSet)
    }

    func testSeedFromExistingSunSchedule() {
        let defaults = UserDefaults(suiteName: "location.tests.\(UUID().uuidString)")!
        var settings = LocationSettings(defaults: defaults)
        settings.seed(from: [
            ScheduleRecord(
                id: "sch-1",
                routineId: "routine-1",
                routineName: "Kitchen lights",
                time: "07:42",
                days: ["mon"],
                timeZone: "Europe/London",
                enabled: true,
                once: false,
                kind: .sunrise,
                placeName: "London",
                latitude: 51.5074,
                longitude: -0.1278
            )
        ])
        XCTAssertTrue(settings.isSet)
        XCTAssertEqual(settings.placeName, "London")
        XCTAssertEqual(settings.timeZone, "Europe/London")
        XCTAssertEqual(settings.latitude, 51.5074)
    }

    func testCurrentLocationStoresPlaceAndCoordinates() {
        let defaults = UserDefaults(suiteName: "location.tests.\(UUID().uuidString)")!
        var settings = LocationSettings(defaults: defaults)
        let match = CurrentLocationPlace.stored(
            locality: "London",
            administrativeArea: "England",
            country: "United Kingdom",
            latitude: 51.5074,
            longitude: -0.1278,
            timeZone: "Europe/London"
        )
        XCTAssertNotNil(match)
        settings.save(match: match!)
        XCTAssertTrue(settings.isSet)
        XCTAssertEqual(settings.placeName, "London")
        XCTAssertEqual(settings.region, "England, United Kingdom")
        XCTAssertEqual(settings.latitude, 51.5074)
        XCTAssertEqual(settings.longitude, -0.1278)
        XCTAssertEqual(settings.timeZone, "Europe/London")
    }

    func testSunScheduleCopiesSettingsLocation() {
        let defaults = UserDefaults(suiteName: "location.tests.\(UUID().uuidString)")!
        var settings = LocationSettings(defaults: defaults)
        settings.save(match: PlaceMatch(name: "London", latitude: 51.5074, longitude: -0.1278, timeZone: "Europe/London", region: "England, United Kingdom"))
        XCTAssertTrue(SunSchedulePlace.canChooseSun(settings: settings))
        let copied = SunSchedulePlace.forNew(settings: settings)
        XCTAssertEqual(copied?.placeName, "London")
        XCTAssertEqual(copied?.timeZone, "Europe/London")
        XCTAssertEqual(copied?.displayLabel, "London, England | Europe/London")
    }

    func testSunOptionsStayDisabledUntilLocationIsSet() {
        let defaults = UserDefaults(suiteName: "location.tests.\(UUID().uuidString)")!
        XCTAssertFalse(SunSchedulePlace.canChooseSun(settings: LocationSettings(defaults: defaults)))
    }

    func testChangeStoresADifferentPlaceOnTheScheduleOnly() {
        let defaults = UserDefaults(suiteName: "location.tests.\(UUID().uuidString)")!
        var settings = LocationSettings(defaults: defaults)
        settings.save(match: PlaceMatch(name: "London", latitude: 51.5074, longitude: -0.1278, timeZone: "Europe/London", region: "England, United Kingdom"))
        let changed = SunSchedulePlace.changed(
            PlaceMatch(name: "Manchester", latitude: 53.4808, longitude: -2.2426, timeZone: "Europe/London", region: "England, United Kingdom")
        )
        XCTAssertEqual(changed.placeName, "Manchester")
        XCTAssertEqual(settings.placeName, "London")
    }

    func testPlaceDisplayLabel() {
        XCTAssertEqual(
            PlaceDisplay.label(name: "London", region: "England, United Kingdom", timeZone: "Europe/London"),
            "London, England | Europe/London"
        )
    }
}
