import Combine
import Foundation

public struct RoutineRow: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var status: RoutineStatus
    public var lastTriggered: Date?
    public var lastTriggeredBySchedule: Bool
    public var nextRun: Date?

    public init(
        id: String,
        name: String,
        status: RoutineStatus = .idle,
        lastTriggered: Date? = nil,
        lastTriggeredBySchedule: Bool = false,
        nextRun: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.status = status
        self.lastTriggered = lastTriggered
        self.lastTriggeredBySchedule = lastTriggeredBySchedule
        self.nextRun = nextRun
    }
}

public struct HistoryRow: Equatable, Identifiable, Sendable {
    public var id: String
    public var routineId: String
    public var routineName: String
    public var at: Date
    public var result: String
    public var scheduled: Bool

    public init(id: String, routineId: String, routineName: String, at: Date, result: String, scheduled: Bool) {
        self.id = id
        self.routineId = routineId
        self.routineName = routineName
        self.at = at
        self.result = result
        self.scheduled = scheduled
    }
}

public struct ManagedRoutine: Equatable, Identifiable, Sendable {
    public var id: String
    public var voiceMonkeyName: String
    public var nickname: String
    public var visibleInMenu: Bool
    public var order: Int
}

public enum TriggerTimeFormat {
    public static func stamp(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        return "\(day(date, calendar: calendar)) \(String(format: "%02d", hour)):\(String(format: "%02d", minute))"
    }

    public static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .day, .month], from: date)
        let day = parts.day ?? 1
        let month = months[(parts.month ?? 1) - 1]
        let year = parts.year ?? 0
        return "\(ordinal(day)) \(month) \(year)"
    }

    public static func lastTriggered(_ date: Date, calendar: Calendar = .current) -> String {
        "Last triggered: \(stamp(date, calendar: calendar))"
    }

    public static func next(_ date: Date, calendar: Calendar = .current) -> String {
        "Next: \(stamp(date, calendar: calendar))"
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    private static func ordinal(_ day: Int) -> String {
        let teen = day % 100
        if (11...13).contains(teen) {
            return "\(day)th"
        }
        switch day % 10 {
        case 1: return "\(day)st"
        case 2: return "\(day)nd"
        case 3: return "\(day)rd"
        default: return "\(day)th"
        }
    }
}

public final class TriggerHistory: @unchecked Sendable {
    private var dates: [String: Date]
    private var scheduled: [String: Bool]
    private var manualRuns: [HistoryRow]
    private let persist: ([String: Date]) -> Void
    private let persistScheduled: ([String: Bool]) -> Void
    private let persistManual: ([HistoryRow]) -> Void

    public init(
        dates: [String: Date] = [:],
        scheduled: [String: Bool] = [:],
        manualRuns: [HistoryRow] = [],
        persistScheduled: @escaping ([String: Bool]) -> Void = { _ in },
        persistManual: @escaping ([HistoryRow]) -> Void = { _ in },
        persist: @escaping ([String: Date]) -> Void = { _ in }
    ) {
        self.dates = dates
        self.scheduled = scheduled
        self.manualRuns = manualRuns
        self.persist = persist
        self.persistScheduled = persistScheduled
        self.persistManual = persistManual
    }

    public func date(for id: String) -> Date? {
        dates[id]
    }

    public func wasScheduled(for id: String) -> Bool {
        scheduled[id] ?? false
    }

    public func record(_ id: String, at date: Date, scheduledByServer: Bool = false) {
        dates[id] = date
        scheduled[id] = scheduledByServer
        persist(dates)
        persistScheduled(scheduled)
    }

    public func manualHistory() -> [HistoryRow] {
        manualRuns
    }

    public func recordManual(_ row: HistoryRow) {
        manualRuns.insert(row, at: 0)
        if manualRuns.count > 500 {
            manualRuns = Array(manualRuns.prefix(500))
        }
        persistManual(manualRuns)
    }

    public static func userDefaults(_ defaults: UserDefaults = .standard) -> TriggerHistory {
        let key = "lastTriggered"
        var dates: [String: Date] = [:]
        for (id, value) in defaults.dictionary(forKey: key) ?? [:] {
            if let number = value as? NSNumber {
                dates[id] = Date(timeIntervalSince1970: number.doubleValue)
            }
        }
        var scheduled: [String: Bool] = [:]
        for (id, value) in defaults.dictionary(forKey: "lastTriggeredScheduled") ?? [:] {
            if let flag = value as? Bool {
                scheduled[id] = flag
            } else if let number = value as? NSNumber {
                scheduled[id] = number.boolValue
            }
        }
        var manualRuns: [HistoryRow] = []
        if let data = defaults.data(forKey: "manualHistory"),
           let decoded = try? JSONDecoder().decode([StoredHistoryRow].self, from: data) {
            manualRuns = decoded.map(\.row)
        }
        return TriggerHistory(
            dates: dates,
            scheduled: scheduled,
            manualRuns: manualRuns,
            persistScheduled: { scheduled in
                defaults.set(scheduled, forKey: "lastTriggeredScheduled")
            },
            persistManual: { rows in
                let stored = rows.map(StoredHistoryRow.init)
                defaults.set(try? JSONEncoder().encode(stored), forKey: "manualHistory")
            },
            persist: { dates in
                defaults.set(dates.mapValues(\.timeIntervalSince1970), forKey: key)
            }
        )
    }
}

private struct StoredHistoryRow: Codable {
    var id: String
    var routineId: String
    var routineName: String
    var at: Date
    var result: String
    var scheduled: Bool

    init(_ row: HistoryRow) {
        id = row.id
        routineId = row.routineId
        routineName = row.routineName
        at = row.at
        result = row.result
        scheduled = row.scheduled
    }

    var row: HistoryRow {
        HistoryRow(id: id, routineId: routineId, routineName: routineName, at: at, result: result, scheduled: scheduled)
    }
}

@MainActor
public final class MenuModel: ObservableObject {
    public enum Phase: Equatable {
        case loading
        case ready
        case missingToken
        case failed(String)
    }

    @Published public private(set) var rows: [RoutineRow] = []
    @Published public private(set) var dockRows: [RoutineRow] = []
    @Published public private(set) var banner: String?
    @Published public private(set) var phase: Phase = .loading
    @Published public private(set) var managedRoutines: [ManagedRoutine] = []
    @Published public private(set) var scheduleServerConfigured = false
    @Published public private(set) var scheduleBanner: String?
    @Published public private(set) var isChecking = false
    @Published public private(set) var schedules: [ScheduleRecord] = []
    @Published public private(set) var upcoming: [UpcomingRun] = []
    @Published public private(set) var scheduleNextRuns: [UpcomingRun] = []
    @Published public private(set) var recentRuns: [ScheduledRun] = []
    @Published public private(set) var historyRows: [HistoryRow] = []
    @Published public private(set) var allHistoryRows: [HistoryRow] = []
    @Published public private(set) var historyRoutineId: String?
    @Published public private(set) var historyFrom: Date?
    @Published public private(set) var historyTo: Date?
    @Published public private(set) var lastScheduleLoadSucceeded = false

    private let tokens: any TokenStoring
    private let makeTransport: () -> any HTTPTransport
    private let history: TriggerHistory
    private let now: () -> Date
    private let preferencesDefaults: UserDefaults
    private let scheduleSettings: ScheduleSettings
    private let makeScheduleTransport: () -> any HTTPTransport
    private var reloadGeneration = 0
    private var scheduleGeneration = 0
    private var visibleRefreshGeneration = 0
    private var scheduleRefresh: Task<Void, Never>?
    private var routineNextRuns: [UpcomingRun]?

    public init(
        tokens: any TokenStoring = KeychainTokenStore(),
        makeTransport: @escaping () -> any HTTPTransport = { URLSessionTransport() },
        history: TriggerHistory = .userDefaults(),
        now: @escaping () -> Date = Date.init,
        preferencesDefaults: UserDefaults = .standard,
        scheduleSettings: ScheduleSettings = ScheduleSettings(),
        makeScheduleTransport: @escaping () -> any HTTPTransport = { URLSessionTransport() }
    ) {
        self.tokens = tokens
        self.makeTransport = makeTransport
        self.history = history
        self.now = now
        self.preferencesDefaults = preferencesDefaults
        self.scheduleSettings = scheduleSettings
        self.makeScheduleTransport = makeScheduleTransport
        self.scheduleServerConfigured = scheduleSettings.isConfigured()
        rebuildHistory()
    }

    public var hasSavedToken: Bool {
        !trimmedToken().isEmpty
    }

    public func savedVoiceMonkeyToken() -> String {
        trimmedToken()
    }

    public var hasSavedScheduleSecret: Bool {
        !scheduleSettings.secret().isEmpty
    }

    public var canResetScheduleServer: Bool {
        !scheduleSettings.address().isEmpty || hasSavedScheduleSecret
    }

    public var scheduleServerAddress: String {
        let saved = scheduleSettings.address()
        return saved.isEmpty ? ScheduleSettings.defaultAddress : saved
    }

    public func saveToken(_ raw: String) -> String? {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return "Enter an API token" }
        do {
            try tokens.save(token)
            return nil
        } catch {
            return "Could not save the token"
        }
    }

    public func clearToken() -> String? {
        do {
            try tokens.delete()
            return nil
        } catch {
            return "Could not clear the token"
        }
    }

    public func saveScheduleServer(address: String, secret: String) -> String? {
        do {
            try scheduleSettings.save(address: address, secret: secret)
            scheduleServerConfigured = scheduleSettings.isConfigured()
            invalidateScheduleRefresh()
            return nil
        } catch let error as UserFacingError {
            return error.message
        } catch {
            return "Could not save the schedule server"
        }
    }

    public func resetScheduleServer() -> String? {
        do {
            try scheduleSettings.reset()
            scheduleServerConfigured = scheduleSettings.isConfigured()
            invalidateScheduleRefresh()
            schedules = []
            upcoming = []
            scheduleNextRuns = []
            recentRuns = []
            lastScheduleLoadSucceeded = false
            scheduleBanner = nil
            return nil
        } catch {
            return "Could not reset the schedule server"
        }
    }

    public func createSchedule(_ draft: ScheduleDraft) async -> String? {
        await mutateSchedule { client in
            _ = try await client.create(draft)
        }
    }

    public func updateSchedule(id: String, draft: ScheduleDraft) async -> String? {
        await mutateSchedule { client in
            _ = try await client.update(id: id, draft: draft)
        }
    }

    public func deleteSchedule(id: String) async -> String? {
        await mutateSchedule { client in
            try await client.delete(id: id)
        }
    }

    public func skipNext(scheduleId: String) async -> String? {
        guard let at = nextOccurrence(forSchedule: scheduleId) else {
            return "No upcoming runs"
        }
        return await mutateSchedule { client in
            try await client.skip(id: scheduleId, at: at)
        }
    }

    public func nextOccurrence(forSchedule id: String) -> Date? {
        if let run = scheduleNextRuns.first(where: { $0.scheduleId == id }) {
            return run.at
        }
        if let run = upcoming.first(where: { $0.scheduleId == id }) {
            return run.at
        }
        guard let schedule = schedules.first(where: { $0.id == id }), schedule.kind == .clock else { return nil }
        return ScheduleTime.nextRun(of: schedule, after: now())
    }

    public var menuUpcoming: [UpcomingRun] {
        let source = scheduleNextRuns.isEmpty ? uniqueUpcomingBySchedule() : scheduleNextRuns
        return Array(source.sorted { $0.at < $1.at }.prefix(10))
    }

    public func setScheduleEnabled(id: String, enabled: Bool) async -> String? {
        guard let schedule = schedules.first(where: { $0.id == id }) else {
            return "Could not reach the schedule server"
        }
        return await updateSchedule(
            id: id,
            draft: ScheduleDraft(
                routineId: schedule.routineId,
                routineName: schedule.routineName,
                time: schedule.time,
                days: schedule.days,
                timeZone: schedule.timeZone,
                enabled: enabled,
                kind: schedule.kind,
                placeName: schedule.placeName,
                latitude: schedule.latitude,
                longitude: schedule.longitude
            )
        )
    }

    private func mutateSchedule(_ work: (ScheduleClient) async throws -> Void) async -> String? {
        guard scheduleSettings.isConfigured(), let baseURL = URL(string: scheduleSettings.address()) else {
            return "Schedules need the schedule server."
        }
        let client = ScheduleClient(
            baseURL: baseURL,
            secret: scheduleSettings.secret(),
            transport: makeScheduleTransport()
        )
        do {
            try await work(client)
            invalidateScheduleRefresh()
            await refreshSchedules()
            return nil
        } catch let error as UserFacingError {
            return error.message
        } catch {
            return "Could not reach the schedule server"
        }
    }

    public func clearTransientMessages() {
        banner = nil
        scheduleBanner = nil
        isChecking = false
        if case .failed = phase {
            phase = dockRows.isEmpty ? .loading : .ready
        }
        clearAcceptedStatus()
        clearFailedStatuses()
    }

    public func refreshVisibleSurfaces() async {
        visibleRefreshGeneration += 1
        let generation = visibleRefreshGeneration
        banner = nil
        scheduleBanner = nil
        isChecking = true
        invalidateScheduleRefresh()
        await reload()
        await refreshSchedules()
        guard generation == visibleRefreshGeneration else { return }
        isChecking = false
    }

    public func reload() async {
        reloadGeneration += 1
        let generation = reloadGeneration
        let token = trimmedToken()
        guard !token.isEmpty else {
            rows = []
            dockRows = []
            managedRoutines = []
            banner = nil
            phase = .missingToken
            return
        }
        if dockRows.isEmpty {
            phase = .loading
        }
        let client = VoiceMonkeyClient(token: token, transport: makeTransport())
        do {
            let fetched = try await client.routineTriggers()
            guard generation == reloadGeneration else { return }
            let fetchedPreferences = RoutinePreferences.applying(
                RoutinePreferences.load(from: preferencesDefaults),
                to: fetched
            )
            RoutinePreferences.save(fetchedPreferences, to: preferencesDefaults)
            managedRoutines = fetchedPreferences.compactMap { preference in
                guard let trigger = fetched.first(where: { $0.id == preference.id }) else { return nil }
                return ManagedRoutine(
                    id: preference.id,
                    voiceMonkeyName: trigger.name,
                    nickname: preference.nickname,
                    visibleInMenu: preference.visibleInMenu,
                    order: preference.order
                )
            }
            applyManagedRoutinesToRows()
            banner = nil
            phase = .ready
        } catch {
            guard generation == reloadGeneration else { return }
            if dockRows.isEmpty {
                let message = (error as? UserFacingError)?.message ?? "Could not reach Voice Monkey"
                banner = nil
                phase = .failed(message)
            } else {
                banner = "Could not refresh"
                phase = .ready
            }
        }
    }

    public func refreshSchedules() async {
        if let scheduleRefresh {
            await finishScheduleRefresh(scheduleRefresh)
            return
        }
        scheduleServerConfigured = scheduleSettings.isConfigured()
        guard scheduleServerConfigured, let baseURL = URL(string: scheduleSettings.address()) else {
            invalidateScheduleRefresh()
            scheduleBanner = nil
            lastScheduleLoadSucceeded = false
            return
        }
        let client = ScheduleClient(
            baseURL: baseURL,
            secret: scheduleSettings.secret(),
            transport: makeScheduleTransport()
        )
        scheduleGeneration += 1
        let generation = scheduleGeneration
        let task = Task { @MainActor in
            await self.loadSchedules(using: client, generation: generation)
            if generation == self.scheduleGeneration {
                self.scheduleRefresh = nil
            }
        }
        scheduleRefresh = task
        await finishScheduleRefresh(task)
    }

    private func finishScheduleRefresh(_ task: Task<Void, Never>) async {
        var current = task
        while true {
            await current.value
            guard let newer = scheduleRefresh, newer != current else { return }
            current = newer
        }
    }

    private func invalidateScheduleRefresh() {
        scheduleGeneration += 1
        scheduleRefresh = nil
    }

    private func loadSchedules(using client: ScheduleClient, generation: Int) async {
        do {
            let snapshot = try await client.snapshot()
            guard generation == scheduleGeneration else { return }
            schedules = snapshot.schedules.sorted { left, right in
                if left.enabled != right.enabled { return left.enabled && !right.enabled }
                let leftNext = snapshot.scheduleNextRuns?.first(where: { $0.scheduleId == left.id })?.at
                    ?? snapshot.upcoming.first(where: { $0.scheduleId == left.id })?.at
                let rightNext = snapshot.scheduleNextRuns?.first(where: { $0.scheduleId == right.id })?.at
                    ?? snapshot.upcoming.first(where: { $0.scheduleId == right.id })?.at
                switch (leftNext, rightNext) {
                case let (leftDate?, rightDate?):
                    if leftDate != rightDate { return leftDate < rightDate }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
                return left.time < right.time
            }
            upcoming = Array(snapshot.upcoming.prefix(10))
            routineNextRuns = snapshot.routineNextRuns
            scheduleNextRuns = snapshot.scheduleNextRuns ?? uniqueUpcomingBySchedule(from: snapshot.upcoming)
            recentRuns = Array(snapshot.runs.prefix(500))
            var location = LocationSettings(defaults: preferencesDefaults)
            location.seed(from: schedules)
            for run in snapshot.runs where run.result == "Sent to Alexa" {
                if let existing = history.date(for: run.routineId) {
                    if existing > run.at {
                        continue
                    }
                    if abs(existing.timeIntervalSince(run.at)) < 1 {
                        history.record(run.routineId, at: existing, scheduledByServer: true)
                        continue
                    }
                }
                history.record(run.routineId, at: run.at, scheduledByServer: true)
            }
            rebuildHistory()
            applyScheduleTimes()
            scheduleBanner = nil
            lastScheduleLoadSucceeded = true
        } catch let error as UserFacingError {
            guard generation == scheduleGeneration else { return }
            scheduleBanner = error.message
            lastScheduleLoadSucceeded = false
        } catch {
            guard generation == scheduleGeneration else { return }
            scheduleBanner = "Could not reach the schedule server"
            lastScheduleLoadSucceeded = false
        }
    }

    public func saveRoutinePreferences(_ routines: [ManagedRoutine]) {
        let preferences = routines.enumerated().map { index, routine in
            RoutinePreference(
                id: routine.id,
                nickname: routine.nickname,
                visibleInMenu: routine.visibleInMenu,
                order: index
            )
        }
        RoutinePreferences.save(preferences, to: preferencesDefaults)
        managedRoutines = routines.enumerated().map { index, routine in
            var copy = routine
            copy.order = index
            return copy
        }
        applyManagedRoutinesToRows()
    }

    private func applyManagedRoutinesToRows() {
        let display = managedRoutines.map { routine in
            RoutineTrigger(
                id: routine.id,
                name: RoutinePreferences.displayName(
                    voiceMonkeyName: routine.voiceMonkeyName,
                    preference: RoutinePreference(
                        id: routine.id,
                        nickname: routine.nickname,
                        visibleInMenu: routine.visibleInMenu,
                        order: routine.order
                    )
                )
            )
        }
        dockRows = Self.merge(existing: dockRows, fetched: display, history: history)
        let visibleIDs = Set(managedRoutines.filter(\.visibleInMenu).map(\.id))
        rows = dockRows.filter { visibleIDs.contains($0.id) }
        applyScheduleTimes()
    }

    public func clearAcceptedStatus() {
        dockRows = dockRows.map { row in
            guard case .success = row.status else { return row }
            var copy = row
            copy.status = .idle
            return copy
        }
        rows = rows.map { row in
            guard case .success = row.status else { return row }
            var copy = row
            copy.status = .idle
            return copy
        }
    }

    private func clearFailedStatuses() {
        dockRows = dockRows.map { row in
            guard case .failure = row.status else { return row }
            var copy = row
            copy.status = .idle
            return copy
        }
        rows = rows.map { row in
            guard case .failure = row.status else { return row }
            var copy = row
            copy.status = .idle
            return copy
        }
    }

    public func trigger(id: String) async {
        guard let index = dockRows.firstIndex(where: { $0.id == id }) else { return }
        if dockRows[index].status == .triggering { return }
        updateStatus(.triggering, id: id)

        let token = trimmedToken()
        guard !token.isEmpty else {
            updateStatus(.failure("API token was rejected"), id: id)
            return
        }
        let client = VoiceMonkeyClient(token: token, transport: makeTransport())
        let status = await client.trigger(deviceID: id)
        updateStatus(status, id: id)
        if case .success(let result) = status {
            let triggeredAt = now()
            history.record(id, at: triggeredAt, scheduledByServer: false)
            history.recordManual(
                HistoryRow(
                    id: "manual-\(id)-\(triggeredAt.timeIntervalSince1970)",
                    routineId: id,
                    routineName: dockRows.first(where: { $0.id == id })?.name ?? id,
                    at: triggeredAt,
                    result: result,
                    scheduled: false
                )
            )
            rebuildHistory()
            updateLastTriggered(triggeredAt, id: id, scheduled: false)
        }
    }

    static func merge(existing: [RoutineRow], fetched: [RoutineTrigger], history: TriggerHistory) -> [RoutineRow] {
        let previous = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        return fetched.map { trigger in
            var row = RoutineRow(id: trigger.id, name: trigger.name)
            if let old = previous[trigger.id] {
                if old.status != .idle {
                    row.status = old.status
                }
                row.lastTriggered = old.lastTriggered
            }
            row.lastTriggered = row.lastTriggered ?? history.date(for: trigger.id)
            row.lastTriggeredBySchedule = history.wasScheduled(for: trigger.id)
            return row
        }
    }

    private func applyScheduleTimes() {
        var updatedDock = dockRows
        for index in updatedDock.indices {
            let id = updatedDock[index].id
            updatedDock[index].lastTriggered = history.date(for: id) ?? updatedDock[index].lastTriggered
            updatedDock[index].lastTriggeredBySchedule = history.wasScheduled(for: id)
            updatedDock[index].nextRun = nextRun(for: id)
        }
        dockRows = updatedDock
        let visibleIDs = Set(managedRoutines.filter(\.visibleInMenu).map(\.id))
        rows = dockRows.filter { visibleIDs.contains($0.id) }
    }

    private func uniqueUpcomingBySchedule(from runs: [UpcomingRun]? = nil) -> [UpcomingRun] {
        var seen = Set<String>()
        return (runs ?? upcoming).filter { run in
            seen.insert(run.scheduleId).inserted
        }
    }

    private func nextRun(for routineId: String) -> Date? {
        if let routineNextRuns {
            return routineNextRuns.first(where: { $0.routineId == routineId })?.at
        }
        if let run = upcoming.first(where: { $0.routineId == routineId }) {
            return run.at
        }
        let current = now()
        return schedules
            .filter { $0.routineId == routineId && $0.kind == .clock }
            .compactMap { ScheduleTime.nextRun(of: $0, after: current) }
            .min()
    }

    private func trimmedToken() -> String {
        tokens.load()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func updateStatus(_ status: RoutineStatus, id: String) {
        if let index = dockRows.firstIndex(where: { $0.id == id }) {
            var updated = dockRows
            updated[index].status = status
            dockRows = updated
        }
        if let index = rows.firstIndex(where: { $0.id == id }) {
            var updated = rows
            updated[index].status = status
            rows = updated
        }
    }

    private func updateLastTriggered(_ date: Date, id: String, scheduled: Bool) {
        if let index = dockRows.firstIndex(where: { $0.id == id }) {
            var updated = dockRows
            updated[index].lastTriggered = date
            updated[index].lastTriggeredBySchedule = scheduled
            dockRows = updated
        }
        if let index = rows.firstIndex(where: { $0.id == id }) {
            var updated = rows
            updated[index].lastTriggered = date
            updated[index].lastTriggeredBySchedule = scheduled
            rows = updated
        }
    }

    public func setHistoryRoutineFilter(_ routineId: String?) {
        historyRoutineId = routineId
        applyHistoryFilter()
    }

    public func setHistoryDateFilter(from: Date?, to: Date?) {
        historyFrom = from
        historyTo = to
        applyHistoryFilter()
    }

    public func clearHistoryFilters() {
        historyRoutineId = nil
        historyFrom = nil
        historyTo = nil
        applyHistoryFilter()
    }

    private func rebuildHistory() {
        let scheduled = recentRuns.map { run in
            HistoryRow(
                id: run.id,
                routineId: run.routineId,
                routineName: run.routineName,
                at: run.at,
                result: run.result,
                scheduled: true
            )
        }
        allHistoryRows = (history.manualHistory() + scheduled).sorted { $0.at > $1.at }
        applyHistoryFilter()
    }

    private func applyHistoryFilter() {
        historyRows = HistoryFilter.rows(
            allHistoryRows,
            routineId: historyRoutineId,
            from: historyFrom,
            to: historyTo
        )
    }
}
