import XCTest
@testable import VoiceMonkeyCore

@MainActor
final class ScheduleModelTests: XCTestCase {
    func testCreateUpdateEnableAndDeleteRefreshTheList() async {
        let server = FakeScheduleServer()
        let model = makeModel(server)

        let created = await model.createSchedule(draft())
        XCTAssertNil(created)
        XCTAssertEqual(model.schedules.map(\.time), ["07:30"])
        let id = model.schedules[0].id

        let updated = await model.updateSchedule(id: id, draft: draft(time: "09:00"))
        XCTAssertNil(updated)
        XCTAssertEqual(model.schedules.map(\.time), ["09:00"])

        let paused = await model.setScheduleEnabled(id: id, enabled: false)
        XCTAssertNil(paused)
        XCTAssertEqual(model.schedules.first?.enabled, false)

        let enabled = await model.setScheduleEnabled(id: id, enabled: true)
        XCTAssertNil(enabled)
        XCTAssertEqual(model.schedules.first?.enabled, true)
        XCTAssertEqual(model.schedules.first?.time, "09:00")

        let deleted = await model.deleteSchedule(id: id)
        XCTAssertNil(deleted)
        XCTAssertEqual(model.schedules, [])
    }

    func testFailedSaveLeavesTheListUnchanged() async {
        let server = FakeScheduleServer()
        let model = makeModel(server)
        _ = await model.createSchedule(draft())
        let before = model.schedules
        let id = before[0].id

        await server.rejectMutations(status: 400, body: "Invalid schedule")
        let createFailure = await model.createSchedule(draft(time: "10:00"))
        XCTAssertEqual(createFailure, "Invalid schedule")
        let updateFailure = await model.updateSchedule(id: id, draft: draft(time: "11:00"))
        XCTAssertEqual(updateFailure, "Invalid schedule")
        let enableFailure = await model.setScheduleEnabled(id: id, enabled: false)
        XCTAssertEqual(enableFailure, "Invalid schedule")
        XCTAssertEqual(model.schedules, before)

        await server.rejectMutations(status: 401, body: "Unauthorized")
        let deleteFailure = await model.deleteSchedule(id: id)
        XCTAssertEqual(deleteFailure, "The schedule server rejected the secret")
        XCTAssertEqual(model.schedules, before)
    }

    func testConcurrentRefreshesShareOneRequest() async {
        let server = FakeScheduleServer()
        let model = makeModel(server)
        await server.holdNextSnapshot()

        let first = Task { await model.refreshSchedules() }
        await server.waitForHeldSnapshot()
        let second = Task { await model.refreshSchedules() }
        for _ in 0..<20 { await Task.yield() }
        await server.releaseHeldSnapshot()
        await first.value
        await second.value

        let count = await server.snapshotCount
        XCTAssertEqual(count, 1)
    }

    func testOlderSnapshotCannotOverwriteANewerList() async {
        let server = FakeScheduleServer()
        let model = makeModel(server)
        await server.holdNextSnapshot()

        let stale = Task { await model.refreshSchedules() }
        await server.waitForHeldSnapshot()
        let created = await model.createSchedule(draft())
        XCTAssertNil(created)
        XCTAssertEqual(model.schedules.count, 1)

        await server.releaseHeldSnapshot()
        await stale.value
        XCTAssertEqual(model.schedules.count, 1)
    }

    func testOlderFailureCannotRestoreTheUnreachableBanner() async {
        let server = FakeScheduleServer()
        let model = makeModel(server)
        await server.holdNextSnapshot(fail: true)

        let stale = Task { await model.refreshSchedules() }
        await server.waitForHeldSnapshot()
        XCTAssertNil(model.saveScheduleServer(address: "https://scheduler.example.test", secret: "schedule-secret"))
        await model.refreshSchedules()
        XCTAssertNil(model.scheduleBanner)

        await server.releaseHeldSnapshot()
        await stale.value
        XCTAssertNil(model.scheduleBanner)
    }

    func testMenuNextUsesTheRoutinesOwnNextRunOutsideTheGlobalTen() async {
        let busy = (0..<10).map { index in
            """
            {"scheduleId":"busy-\(index)","routineId":"busy","routineName":"Busy","at":"2026-12-29T\(13 + index):00:00Z"}
            """
        }.joined(separator: ",")
        let snapshot = Data("""
        {"schedules":[
           {"id":"busy-0","routineId":"busy","routineName":"Busy","time":"13:00","days":["tue"],"timeZone":"UTC","enabled":true,"once":false},
           {"id":"later-1","routineId":"later","routineName":"Later","time":"06:00","days":["sat"],"timeZone":"UTC","enabled":true,"once":false},
           {"id":"paused-1","routineId":"paused","routineName":"Paused","time":"06:00","days":["sat"],"timeZone":"UTC","enabled":false,"once":false}
         ],
         "upcoming":[\(busy)],
         "routineNextRuns":[
           {"scheduleId":"busy-0","routineId":"busy","routineName":"Busy","at":"2026-12-29T13:00:00Z"},
           {"scheduleId":"later-1","routineId":"later","routineName":"Later","at":"2027-01-02T06:00:00Z"}
         ],
         "runs":[]}
        """.utf8)
        let model = makeModel(RecordingTransport { _ in HTTPResponse(status: 200, data: snapshot) })
        await model.reload()
        await model.refreshSchedules()

        XCTAssertEqual(model.upcoming.count, 10)
        XCTAssertFalse(model.upcoming.contains { $0.routineId == "later" })
        XCTAssertEqual(model.rows.first { $0.id == "later" }?.nextRun, date("2027-01-02T06:00:00Z"))
        XCTAssertEqual(model.rows.first { $0.id == "busy" }?.nextRun, date("2026-12-29T13:00:00Z"))
        XCTAssertNil(model.rows.first { $0.id == "paused" }?.nextRun)
    }

    func testMenuNextFallsBackToTheScheduleWhenTheSnapshotOmitsPerRoutineRuns() async {
        let snapshot = Data("""
        {"schedules":[
           {"id":"later-1","routineId":"later","routineName":"Later","time":"06:00","days":["sat"],"timeZone":"UTC","enabled":true,"once":false},
           {"id":"paused-1","routineId":"paused","routineName":"Paused","time":"06:00","days":["sat"],"timeZone":"UTC","enabled":false,"once":false}
         ],
         "upcoming":[{"scheduleId":"busy-0","routineId":"busy","routineName":"Busy","at":"2026-12-29T13:00:00Z"}],
         "runs":[]}
        """.utf8)
        let model = makeModel(RecordingTransport { _ in HTTPResponse(status: 200, data: snapshot) })
        await model.reload()
        await model.refreshSchedules()

        XCTAssertEqual(model.rows.first { $0.id == "later" }?.nextRun, date("2027-01-02T06:00:00Z"))
        XCTAssertNil(model.rows.first { $0.id == "paused" }?.nextRun)
    }

    private func makeModel(_ scheduleTransport: any HTTPTransport) -> MenuModel {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"busy","name":"Busy","capability":"routines"},
          {"id":"later","name":"Later","capability":"routines"},
          {"id":"paused","name":"Paused","capability":"routines"}
        ]}
        """.utf8)
        let voice = RecordingTransport { request in
            XCTAssertEqual(request.url?.path, "/devices")
            return HTTPResponse(status: 200, data: devices)
        }
        let now = date("2026-12-29T12:00:00Z")
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            history: TriggerHistory(),
            now: { now },
            preferencesDefaults: UserDefaults(suiteName: "schedule-model-\(UUID().uuidString)")!,
            scheduleSettings: ScheduleSettings(
                defaults: UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!,
                secrets: MemoryTokenStore()
            ),
            makeScheduleTransport: { scheduleTransport }
        )
        XCTAssertNil(model.saveScheduleServer(address: "https://scheduler.example.test", secret: "schedule-secret"))
        return model
    }

    private func draft(time: String = "07:30") -> ScheduleDraft {
        ScheduleDraft(routineId: "busy", routineName: "Busy", time: time, days: ["mon"], timeZone: "UTC", enabled: true)
    }

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }
}

private actor FakeScheduleServer: HTTPTransport {
    private var schedules: [ScheduleRecord] = []
    private var nextId = 1
    private var rejection: HTTPResponse?
    private var holdNext = false
    private var holdFails = false
    private var held: CheckedContinuation<Void, Never>?
    private(set) var snapshotCount = 0

    func rejectMutations(status: Int, body: String) {
        rejection = HTTPResponse(status: status, data: Data(body.utf8))
    }

    func holdNextSnapshot(fail: Bool = false) {
        holdNext = true
        holdFails = fail
    }

    func waitForHeldSnapshot() async {
        for _ in 0..<100 where held == nil {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotNil(held)
    }

    func releaseHeldSnapshot() {
        held?.resume()
        held = nil
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let path = request.url?.path ?? ""
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if path == "/v1/snapshot" {
            snapshotCount += 1
            let data = try encoder.encode(ScheduleSnapshot(schedules: schedules, upcoming: [], routineNextRuns: nil, scheduleNextRuns: nil, runs: []))
            if holdNext {
                holdNext = false
                let fails = holdFails
                await withCheckedContinuation { held = $0 }
                if fails { throw URLError(.cannotConnectToHost) }
            }
            return HTTPResponse(status: 200, data: data)
        }
        if let rejection { return rejection }
        let id = request.url?.lastPathComponent ?? ""
        if request.httpMethod == "DELETE" {
            schedules.removeAll { $0.id == id }
            return HTTPResponse(status: 204, data: Data())
        }
        let body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any] ?? [:]
        let days = body["days"] as? [String] ?? []
        let recordId: String
        if request.httpMethod == "POST" {
            recordId = "sch-\(nextId)"
            nextId += 1
        } else {
            recordId = id
            schedules.removeAll { $0.id == id }
        }
        let record = ScheduleRecord(
            id: recordId,
            routineId: body["routineId"] as? String ?? "",
            routineName: body["routineName"] as? String ?? "",
            time: body["time"] as? String ?? "",
            days: days,
            timeZone: body["timeZone"] as? String ?? "",
            enabled: body["enabled"] as? Bool ?? true,
            once: days.isEmpty
        )
        schedules.append(record)
        return HTTPResponse(status: 200, data: try encoder.encode(record))
    }
}
