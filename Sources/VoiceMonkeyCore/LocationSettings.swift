import Foundation

public struct LocationSettings {
    public static let placeKey = "locationPlaceName"
    public static let regionKey = "locationRegion"
    public static let latitudeKey = "locationLatitude"
    public static let longitudeKey = "locationLongitude"
    public static let timeZoneKey = "locationTimeZone"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var placeName: String {
        get { defaults.string(forKey: Self.placeKey) ?? "" }
        set { defaults.set(newValue, forKey: Self.placeKey) }
    }

    public var region: String {
        get { defaults.string(forKey: Self.regionKey) ?? "" }
        set { defaults.set(newValue, forKey: Self.regionKey) }
    }

    public var latitude: Double? {
        get { defaults.object(forKey: Self.latitudeKey) as? Double }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.latitudeKey)
            } else {
                defaults.removeObject(forKey: Self.latitudeKey)
            }
        }
    }

    public var longitude: Double? {
        get { defaults.object(forKey: Self.longitudeKey) as? Double }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.longitudeKey)
            } else {
                defaults.removeObject(forKey: Self.longitudeKey)
            }
        }
    }

    public var timeZone: String {
        get { defaults.string(forKey: Self.timeZoneKey) ?? "" }
        set { defaults.set(newValue, forKey: Self.timeZoneKey) }
    }

    public var isSet: Bool {
        !placeName.isEmpty && latitude != nil && longitude != nil && !timeZone.isEmpty
    }

    public var displayLabel: String {
        PlaceDisplay.label(name: placeName, region: region, timeZone: timeZone)
    }

    public mutating func save(match: PlaceMatch) {
        placeName = match.name
        region = match.region
        latitude = match.latitude
        longitude = match.longitude
        timeZone = match.timeZone
    }

    public mutating func seed(from schedules: [ScheduleRecord]) {
        guard !isSet else { return }
        guard let schedule = schedules.first(where: {
            ($0.kind == .sunrise || $0.kind == .sunset)
                && ($0.placeName?.isEmpty == false)
                && $0.latitude != nil
                && $0.longitude != nil
                && !$0.timeZone.isEmpty
        }) else { return }
        placeName = schedule.placeName ?? ""
        latitude = schedule.latitude
        longitude = schedule.longitude
        timeZone = schedule.timeZone
    }
}
