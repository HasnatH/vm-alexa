import Foundation

public struct SchedulePlace: Equatable, Sendable {
    public var placeName: String
    public var region: String
    public var latitude: Double
    public var longitude: Double
    public var timeZone: String

    public init(placeName: String, region: String, latitude: Double, longitude: Double, timeZone: String) {
        self.placeName = placeName
        self.region = region
        self.latitude = latitude
        self.longitude = longitude
        self.timeZone = timeZone
    }

    public var displayLabel: String {
        PlaceDisplay.label(name: placeName, region: region, timeZone: timeZone)
    }
}

public enum CurrentLocationPlace {
    public static func stored(
        locality: String?,
        administrativeArea: String?,
        country: String?,
        latitude: Double,
        longitude: Double,
        timeZone: String
    ) -> PlaceMatch? {
        let name = locality?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty, !timeZone.isEmpty else { return nil }
        return PlaceMatch(
            name: name,
            latitude: latitude,
            longitude: longitude,
            timeZone: timeZone,
            region: PlaceDisplay.region(admin1: administrativeArea, country: country, name: name)
        )
    }
}

public enum SunSchedulePlace {
    public static func canChooseSun(settings: LocationSettings) -> Bool {
        settings.isSet
    }

    public static func forNew(settings: LocationSettings) -> SchedulePlace? {
        guard settings.isSet, let latitude = settings.latitude, let longitude = settings.longitude else {
            return nil
        }
        return SchedulePlace(
            placeName: settings.placeName,
            region: settings.region,
            latitude: latitude,
            longitude: longitude,
            timeZone: settings.timeZone
        )
    }

    public static func forEdit(_ schedule: ScheduleRecord) -> SchedulePlace? {
        guard let placeName = schedule.placeName, !placeName.isEmpty,
              let latitude = schedule.latitude,
              let longitude = schedule.longitude,
              !schedule.timeZone.isEmpty else {
            return nil
        }
        return SchedulePlace(
            placeName: placeName,
            region: "",
            latitude: latitude,
            longitude: longitude,
            timeZone: schedule.timeZone
        )
    }

    public static func changed(_ match: PlaceMatch) -> SchedulePlace {
        SchedulePlace(
            placeName: match.name,
            region: match.region,
            latitude: match.latitude,
            longitude: match.longitude,
            timeZone: match.timeZone
        )
    }
}
