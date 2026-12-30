import Foundation

public enum HistoryFilter {
    public static func rows(
        _ rows: [HistoryRow],
        routineId: String?,
        from: Date? = nil,
        to: Date? = nil,
        calendar: Calendar = .current
    ) -> [HistoryRow] {
        var matched = routineId.map { id in rows.filter { $0.routineId == id } } ?? rows
        if let from {
            let start = calendar.startOfDay(for: from)
            matched = matched.filter { $0.at >= start }
        }
        if let to {
            let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
            matched = matched.filter { $0.at < end }
        }
        return Array(matched.sorted { $0.at > $1.at }.prefix(50))
    }
}
