import Foundation

public struct HistoryDateRange: Equatable, Sendable {
    public private(set) var start: Date?
    public private(set) var end: Date?

    public init(start: Date? = nil, end: Date? = nil) {
        self.start = start
        self.end = end
    }

    public var from: Date? { start }
    public var to: Date? { end ?? start }
    public var isActive: Bool { start != nil }

    public mutating func select(_ date: Date, calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: date)
        if start == nil || end != nil {
            start = day
            end = nil
            return
        }
        guard let start else { return }
        if day == start {
            end = nil
            return
        }
        if day < start {
            end = start
            self.start = day
        } else {
            end = day
        }
    }

    public mutating func clear() {
        start = nil
        end = nil
    }

    public func dayCount(calendar: Calendar = .current) -> Int {
        guard let from, let to else { return 0 }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
        return days + 1
    }

    public func countLabel(calendar: Calendar = .current) -> String {
        let count = dayCount(calendar: calendar)
        return count == 1 ? "1 day selected" : "\(count) days selected"
    }

    public func datesLabel(calendar: Calendar = .current) -> String {
        guard let from else { return "Dates" }
        let startText = Self.shortDate(from, calendar: calendar)
        guard let end, !calendar.isDate(from, inSameDayAs: end) else { return startText }
        return "\(startText) - \(Self.shortDate(end, calendar: calendar))"
    }

    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard let from, let to else { return false }
        let day = calendar.startOfDay(for: date)
        return day >= calendar.startOfDay(for: from) && day <= calendar.startOfDay(for: to)
    }

    public func isEndpoint(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard let from else { return false }
        if calendar.isDate(date, inSameDayAs: from) { return true }
        if let to, calendar.isDate(date, inSameDayAs: to) { return true }
        return false
    }

    private static func shortDate(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let month = months[(parts.month ?? 1) - 1]
        return "\(parts.day ?? 1) \(month) \(parts.year ?? 0)"
    }
}

public struct HistoryCalendarCell: Equatable, Sendable {
    public var date: Date?
    public var day: Int?
    public var isToday: Bool
    public var selectable: Bool

    public init(date: Date?, day: Int?, isToday: Bool, selectable: Bool) {
        self.date = date
        self.day = day
        self.isToday = isToday
        self.selectable = selectable
    }
}

public enum HistoryCalendarMonth {
    public static let weekdaySymbols = ["S", "M", "T", "W", "T", "F", "S"]
    public static let monthSymbols = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public static func cells(
        for month: Date,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> [HistoryCalendarCell] {
        var sundayCalendar = calendar
        sundayCalendar.firstWeekday = 1
        let start = sundayCalendar.date(from: sundayCalendar.dateComponents([.year, .month], from: month)) ?? month
        let weekday = sundayCalendar.component(.weekday, from: start)
        let leading = weekday - sundayCalendar.firstWeekday
        let dayCount = sundayCalendar.range(of: .day, in: .month, for: start)?.count ?? 0
        let todayStart = sundayCalendar.startOfDay(for: today)
        var cells: [HistoryCalendarCell] = Array(
            repeating: HistoryCalendarCell(date: nil, day: nil, isToday: false, selectable: false),
            count: max(leading, 0)
        )
        for day in 1...dayCount {
            let date = sundayCalendar.date(byAdding: .day, value: day - 1, to: start) ?? start
            let selectable = date <= todayStart
            cells.append(
                HistoryCalendarCell(
                    date: date,
                    day: day,
                    isToday: sundayCalendar.isDate(date, inSameDayAs: todayStart),
                    selectable: selectable
                )
            )
        }
        while cells.count % 7 != 0 {
            cells.append(HistoryCalendarCell(date: nil, day: nil, isToday: false, selectable: false))
        }
        return cells
    }

    public static func title(for month: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: month)
    }

    public static func shift(_ month: Date, by value: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .month, value: value, to: month) ?? month
    }

    public static func shiftYear(_ month: Date, by value: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .year, value: value, to: month) ?? month
    }

    public static func year(of month: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.year, from: month)
    }

    public static func monthNumber(of month: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.month, from: month)
    }

    public static func date(year: Int, month: Int, calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
    }

    public static func canSelect(year: Int, month: Int, today: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard (1...12).contains(month) else { return false }
        let current = calendar.dateComponents([.year, .month], from: today)
        let currentYear = current.year ?? 0
        let currentMonth = current.month ?? 0
        if year < currentYear { return true }
        if year > currentYear { return false }
        return month <= currentMonth
    }
}
