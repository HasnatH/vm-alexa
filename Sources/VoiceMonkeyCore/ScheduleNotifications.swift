import Foundation

public enum ScheduleNotifications {
    public static let key = "notifiedScheduleRuns"

    public static func unseenRuns(from rows: [HistoryRow], alreadyNotified: Set<String>) -> [HistoryRow] {
        rows.filter { $0.scheduled && !alreadyNotified.contains($0.id) }
    }

    public static func seedIfNeeded(history: [HistoryRow], defaults: UserDefaults) {
        guard defaults.object(forKey: key) == nil else { return }
        let ids = history.filter(\.scheduled).map(\.id)
        defaults.set(ids, forKey: key)
    }

    public static func markNotified(_ ids: [String], defaults: UserDefaults) {
        var stored = Set(defaults.stringArray(forKey: key) ?? [])
        stored.formUnion(ids)
        defaults.set(Array(stored), forKey: key)
    }

    public static func trim(history: [HistoryRow], defaults: UserDefaults) {
        let keep = Set(history.filter(\.scheduled).map(\.id))
        let stored = (defaults.stringArray(forKey: key) ?? []).filter { keep.contains($0) }
        defaults.set(stored, forKey: key)
    }
}
