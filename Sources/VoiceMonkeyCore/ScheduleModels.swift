import Foundation

public enum ScheduleKind: String, Codable, Sendable {
    case clock
    case sunrise
    case sunset
}

public struct PlaceMatch: Equatable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var timeZone: String
    public var region: String

    public init(name: String, latitude: Double, longitude: Double, timeZone: String, region: String = "") {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.timeZone = timeZone
        self.region = region
    }
}

public enum ScheduleEditorValidation {
    public static func message(
        repeats: Bool,
        days: [String],
        kind: ScheduleKind,
        place: String?,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) -> String? {
        if repeats && days.isEmpty { return "Choose at least one day" }
        if kind != .clock {
            let trimmed = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if trimmed.isEmpty || latitude == nil || longitude == nil {
                return "Could not find that place"
            }
        }
        return nil
    }
}

public struct ScheduleDraft: Equatable, Encodable, Sendable {
    public var routineId: String
    public var routineName: String
    public var time: String
    public var days: [String]
    public var timeZone: String
    public var enabled: Bool
    public var kind: ScheduleKind
    public var placeName: String?
    public var latitude: Double?
    public var longitude: Double?

    public init(
        routineId: String,
        routineName: String,
        time: String,
        days: [String],
        timeZone: String,
        enabled: Bool,
        kind: ScheduleKind = .clock,
        placeName: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.routineId = routineId
        self.routineName = routineName
        self.time = time
        self.days = days
        self.timeZone = timeZone
        self.enabled = enabled
        self.kind = kind
        self.placeName = placeName
        self.latitude = latitude
        self.longitude = longitude
    }
}

public struct ScheduleRecord: Equatable, Codable, Identifiable, Sendable {
    public var id: String
    public var routineId: String
    public var routineName: String
    public var time: String
    public var days: [String]
    public var timeZone: String
    public var enabled: Bool
    public var once: Bool
    public var kind: ScheduleKind
    public var placeName: String?
    public var latitude: Double?
    public var longitude: Double?

    public init(
        id: String,
        routineId: String,
        routineName: String,
        time: String,
        days: [String],
        timeZone: String,
        enabled: Bool,
        once: Bool,
        kind: ScheduleKind = .clock,
        placeName: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.id = id
        self.routineId = routineId
        self.routineName = routineName
        self.time = time
        self.days = days
        self.timeZone = timeZone
        self.enabled = enabled
        self.once = once
        self.kind = kind
        self.placeName = placeName
        self.latitude = latitude
        self.longitude = longitude
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        routineId = try container.decode(String.self, forKey: .routineId)
        routineName = try container.decode(String.self, forKey: .routineName)
        time = try container.decode(String.self, forKey: .time)
        days = try container.decode([String].self, forKey: .days)
        timeZone = try container.decode(String.self, forKey: .timeZone)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        once = try container.decode(Bool.self, forKey: .once)
        kind = try container.decodeIfPresent(ScheduleKind.self, forKey: .kind) ?? .clock
        placeName = try container.decodeIfPresent(String.self, forKey: .placeName)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
    }
}

public struct UpcomingRun: Equatable, Codable, Identifiable, Sendable {
    public var scheduleId: String
    public var routineId: String
    public var routineName: String
    public var at: Date

    public var id: String {
        "\(scheduleId)-\(at.timeIntervalSince1970)"
    }
}

public struct ScheduledRun: Equatable, Codable, Identifiable, Sendable {
    public var id: String
    public var routineId: String
    public var routineName: String
    public var at: Date
    public var result: String
}

public struct ScheduleSnapshot: Equatable, Codable, Sendable {
    public var schedules: [ScheduleRecord]
    public var upcoming: [UpcomingRun]
    public var routineNextRuns: [UpcomingRun]?
    public var scheduleNextRuns: [UpcomingRun]?
    public var runs: [ScheduledRun]
}

public enum ScheduleRepeatText {
    public static func label(days: [String], kind: ScheduleKind = .clock) -> String {
        let base = clockLabel(days: days)
        switch kind {
        case .clock: return base
        case .sunrise: return days.isEmpty ? "Sunrise" : "Sunrise · \(base)"
        case .sunset: return days.isEmpty ? "Sunset" : "Sunset · \(base)"
        }
    }

    private static func clockLabel(days: [String]) -> String {
        let set = Set(days)
        if set.isEmpty { return "Once" }
        if set == ["mon", "tue", "wed", "thu", "fri"] { return "Weekdays" }
        if set == ["sat", "sun"] { return "Weekends" }
        if set == ["sun", "mon", "tue", "wed", "thu", "fri", "sat"] { return "Every day" }
        let names = ["sun": "Sun", "mon": "Mon", "tue": "Tue", "wed": "Wed", "thu": "Thu", "fri": "Fri", "sat": "Sat"]
        let order = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        if set.count == 6, let missing = order.first(where: { !set.contains($0) }) {
            return "Every day except \(names[missing] ?? missing)"
        }
        return order.compactMap { set.contains($0) ? names[$0] : nil }.joined(separator: " ")
    }
}

public enum ScheduleDays {
    public static let editorOrder = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
    public static let weekdays = ["mon", "tue", "wed", "thu", "fri"]
    public static let weekends = ["sat", "sun"]
    public static let everyDay = editorOrder
}

public enum TimeZoneSearch {
    public static func matches(
        _ query: String,
        in zones: [String] = TimeZone.knownTimeZoneIdentifiers
    ) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return zones }
        let needle = trimmed.lowercased().replacingOccurrences(of: "_", with: " ")
        return zones.filter { zone in
            let haystack = zone.lowercased().replacingOccurrences(of: "_", with: " ")
            let city = haystack.split(separator: "/").last.map(String.init) ?? haystack
            return haystack.contains(needle) || city.contains(needle)
        }
    }
}

public enum ScheduleTime {
    public static func formatInput(previous: String, next: String) -> String {
        let sanitized = sanitize(next)
        if next.count < previous.count {
            if sanitized.hasSuffix(":") {
                return String(sanitized.dropLast())
            }
            return sanitized
        }
        let digits = sanitized.filter(\.isNumber)
        if digits.count == 2, !sanitized.contains(":") {
            return sanitized + ":"
        }
        return sanitized
    }

    public static func sanitize(_ value: String) -> String {
        var hour = ""
        var minute = ""
        var sawColon = false
        for character in value {
            if character == ":" {
                sawColon = true
                continue
            }
            guard character.isASCII, character.isNumber else { continue }
            if sawColon {
                if minute.count < 2 { minute.append(character) }
            } else if hour.count < 2 {
                hour.append(character)
            } else if minute.count < 2 {
                minute.append(character)
            }
        }
        if hour.isEmpty && minute.isEmpty { return "" }
        if !sawColon && minute.isEmpty {
            if hour.count == 2, let value = Int(hour), value > 23 { return "23" }
            return hour
        }
        if minute.count == 2, hour.count == 1 {
            hour = "0" + hour
        }
        if let value = Int(hour), value > 23 { hour = "23" }
        if minute.count == 2, let value = Int(minute), value > 59 { minute = "59" }
        if minute.isEmpty { return sawColon ? "\(hour):" : hour }
        return "\(hour):\(minute)"
    }

    public static func isValid(_ value: String) -> Bool {
        let bytes = Array(value.utf8)
        guard bytes.count == 5, bytes[2] == UInt8(ascii: ":") else { return false }
        let digits = [bytes[0], bytes[1], bytes[3], bytes[4]]
        guard digits.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }) else { return false }
        let values = digits.map { Int($0 - UInt8(ascii: "0")) }
        return values[0] * 10 + values[1] <= 23 && values[2] * 10 + values[3] <= 59
    }

    public static func nextRun(of schedule: ScheduleRecord, after now: Date) -> Date? {
        guard schedule.enabled, isValid(schedule.time), let zone = TimeZone(identifier: schedule.timeZone) else {
            return nil
        }
        let parts = schedule.time.split(separator: ":")
        guard let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let weekdays = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        let start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60)
        let windowStart = start.addingTimeInterval(60)
        let windowEnd = start.addingTimeInterval(8 * 7 * 24 * 3600)
        var day = calendar.startOfDay(for: windowStart)
        while day <= windowEnd {
            let weekday = weekdays[calendar.component(.weekday, from: day) - 1]
            if schedule.once || schedule.days.isEmpty || schedule.days.contains(weekday) {
                var components = calendar.dateComponents([.year, .month, .day], from: day)
                components.hour = hour
                components.minute = minute
                if let candidate = calendar.date(from: components),
                   candidate >= windowStart, candidate <= windowEnd,
                   calendar.component(.hour, from: candidate) == hour,
                   calendar.component(.minute, from: candidate) == minute {
                    return candidate
                }
            }
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = nextDay
        }
        return nil
    }
}
