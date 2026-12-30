import Foundation

public struct RoutinePreference: Equatable, Codable, Sendable {
    public var id: String
    public var nickname: String
    public var visibleInMenu: Bool
    public var order: Int

    public init(id: String, nickname: String, visibleInMenu: Bool, order: Int) {
        self.id = id
        self.nickname = nickname
        self.visibleInMenu = visibleInMenu
        self.order = order
    }
}

public enum RoutinePreferences {
    public static func displayName(voiceMonkeyName: String, preference: RoutinePreference) -> String {
        let nickname = preference.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return nickname.isEmpty ? voiceMonkeyName : nickname
    }

    public static func displayName(routineId: String, storedName: String, routines: [ManagedRoutine]) -> String {
        if let routine = routines.first(where: { $0.id == routineId }) {
            return displayName(
                voiceMonkeyName: routine.voiceMonkeyName,
                preference: RoutinePreference(
                    id: routine.id,
                    nickname: routine.nickname,
                    visibleInMenu: routine.visibleInMenu,
                    order: routine.order
                )
            )
        }
        let stored = storedName.trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? routineId : stored
    }

    public static func applying(_ saved: [RoutinePreference], to fetched: [RoutineTrigger]) -> [RoutinePreference] {
        let savedByID = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let known = fetched.compactMap { savedByID[$0.id] }.sorted { $0.order < $1.order }
        let knownIDs = Set(known.map(\.id))
        let newcomers = fetched
            .filter { !knownIDs.contains($0.id) }
            .map { RoutinePreference(id: $0.id, nickname: "", visibleInMenu: true, order: 0) }
        return (known + newcomers).enumerated().map { index, preference in
            var copy = preference
            copy.order = index
            return copy
        }
    }

    public static func load(from defaults: UserDefaults = .standard) -> [RoutinePreference] {
        guard let data = defaults.data(forKey: "routinePreferences") else { return [] }
        return (try? JSONDecoder().decode([RoutinePreference].self, from: data)) ?? []
    }

    public static func save(_ preferences: [RoutinePreference], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: "routinePreferences")
    }
}
