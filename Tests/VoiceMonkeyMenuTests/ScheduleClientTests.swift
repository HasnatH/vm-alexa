import XCTest
@testable import VoiceMonkeyCore

final class ScheduleClientTests: XCTestCase {
    func testSnapshotSendsTheSecretAndUserAgent() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.absoluteString, "https://scheduler.example.test/v1/snapshot")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer schedule-secret")
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "VoiceMonkeyMenu/1.0")
            XCTAssertFalse(request.url?.absoluteString.contains("schedule-secret") == true)
            return HTTPResponse(status: 200, data: Data("""
            {"schedules":[],"upcoming":[],"runs":[]}
            """.utf8))
        }
        let client = ScheduleClient(
            baseURL: URL(string: "https://scheduler.example.test")!,
            secret: "schedule-secret",
            transport: transport
        )
        let snapshot = try await client.snapshot()
        XCTAssertEqual(snapshot.schedules, [])
        XCTAssertEqual(snapshot.upcoming, [])
        XCTAssertEqual(snapshot.runs, [])
    }

    func testCreateSendsTheScheduleBody() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/v1/schedules")
            let body = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(json["routineId"] as? String, "routine-1")
            XCTAssertEqual(json["time"] as? String, "07:30")
            XCTAssertEqual(json["days"] as? [String], ["mon", "wed"])
            XCTAssertEqual(json["timeZone"] as? String, "Europe/London")
            XCTAssertEqual(json["enabled"] as? Bool, true)
            return HTTPResponse(status: 200, data: Data("""
            {"id":"sch-1","routineId":"routine-1","routineName":"Lamp on","time":"07:30","days":["mon","wed"],"timeZone":"Europe/London","enabled":true,"once":false}
            """.utf8))
        }
        let client = ScheduleClient(
            baseURL: URL(string: "https://scheduler.example.test")!,
            secret: "schedule-secret",
            transport: transport
        )
        let saved = try await client.create(
            ScheduleDraft(
                routineId: "routine-1",
                routineName: "Lamp on",
                time: "07:30",
                days: ["mon", "wed"],
                timeZone: "Europe/London",
                enabled: true
            )
        )
        XCTAssertEqual(saved.id, "sch-1")
        XCTAssertFalse(saved.once)
    }

    func testCreateSendsSunriseFields() async throws {
        let transport = RecordingTransport { request in
            let body = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(json["kind"] as? String, "sunrise")
            XCTAssertEqual(json["placeName"] as? String, "Manchester")
            XCTAssertEqual(json["latitude"] as? Double, 53.4808)
            XCTAssertEqual(json["longitude"] as? Double, -2.2426)
            return HTTPResponse(status: 200, data: Data("""
            {"id":"sch-1","routineId":"routine-1","routineName":"Lamp on","time":"08:25","days":["wed"],"timeZone":"Europe/London","enabled":true,"once":false,"kind":"sunrise","placeName":"Manchester","latitude":53.4808,"longitude":-2.2426}
            """.utf8))
        }
        let client = ScheduleClient(
            baseURL: URL(string: "https://scheduler.example.test")!,
            secret: "schedule-secret",
            transport: transport
        )
        let saved = try await client.create(
            ScheduleDraft(
                routineId: "routine-1",
                routineName: "Lamp on",
                time: "08:25",
                days: ["wed"],
                timeZone: "Europe/London",
                enabled: true,
                kind: .sunrise,
                placeName: "Manchester",
                latitude: 53.4808,
                longitude: -2.2426
            )
        )
        XCTAssertEqual(saved.kind, .sunrise)
    }

    func testMissingKindDecodesAsClock() throws {
        let data = Data("""
        {"id":"sch-1","routineId":"routine-1","routineName":"Lamp on","time":"07:30","days":["mon"],"timeZone":"Europe/London","enabled":true,"once":false}
        """.utf8)
        let record = try JSONDecoder().decode(ScheduleRecord.self, from: data)
        XCTAssertEqual(record.kind, .clock)
    }

    func testSnapshotDecodesFractionalSecondTimestamps() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/v1/snapshot")
            return HTTPResponse(status: 200, data: Data("""
            {
              "schedules": [],
              "upcoming": [
                {
                  "scheduleId": "sch-1",
                  "routineId": "routine-1",
                  "routineName": "Lamp on",
                  "at": "2026-12-30T07:30:00.000Z"
                },
                {
                  "scheduleId": "sch-2",
                  "routineId": "routine-1",
                  "routineName": "Lamp on",
                  "at": "2026-12-30T08:00:00Z"
                }
              ],
              "runs": [
                {
                  "id": "run-1",
                  "routineId": "routine-1",
                  "routineName": "Lamp on",
                  "at": "2026-12-30T07:30:00.000Z",
                  "result": "ok"
                }
              ]
            }
            """.utf8))
        }
        let client = ScheduleClient(
            baseURL: URL(string: "https://scheduler.example.test")!,
            secret: "schedule-secret",
            transport: transport
        )
        let snapshot = try await client.snapshot()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let whole = ISO8601DateFormatter()
        whole.formatOptions = [.withInternetDateTime]
        let expectedFractional = try XCTUnwrap(fractional.date(from: "2026-12-30T07:30:00.000Z"))
        let expectedWhole = try XCTUnwrap(whole.date(from: "2026-12-30T08:00:00Z"))
        XCTAssertEqual(snapshot.upcoming.count, 2)
        XCTAssertEqual(snapshot.upcoming[0].at, expectedFractional)
        XCTAssertEqual(snapshot.upcoming[1].at, expectedWhole)
        XCTAssertEqual(snapshot.runs.count, 1)
        XCTAssertEqual(snapshot.runs[0].at, expectedFractional)
    }

    func testUpcomingRunsWithTheSameScheduleIdRemainDistinct() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let runs = try decoder.decode([UpcomingRun].self, from: Data("""
        [
          {"scheduleId":"sch-1","routineId":"routine-1","routineName":"Lamp on","at":"2026-12-30T07:30:00Z"},
          {"scheduleId":"sch-1","routineId":"routine-1","routineName":"Lamp on","at":"2026-12-31T07:30:00Z"}
        ]
        """.utf8))
        XCTAssertEqual(runs.count, 2)
        XCTAssertEqual(runs[0].scheduleId, runs[1].scheduleId)
        XCTAssertNotEqual(runs[0].at, runs[1].at)
        XCTAssertNotEqual(runs[0].id, runs[1].id)
        XCTAssertEqual(Set(runs.map(\.id)).count, 2)
    }

    func testUpdateSendsTheScheduleBody() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "PUT")
            XCTAssertEqual(request.url?.path, "/v1/schedules/sch-1")
            let body = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(json["time"] as? String, "08:15")
            XCTAssertEqual(json["enabled"] as? Bool, false)
            return HTTPResponse(status: 200, data: Data("""
            {"id":"sch-1","routineId":"routine-1","routineName":"Lamp on","time":"08:15","days":[],"timeZone":"Europe/London","enabled":false,"once":true}
            """.utf8))
        }
        let saved = try await makeClient(transport).update(id: "sch-1", draft: draft(time: "08:15", enabled: false))
        XCTAssertEqual(saved.id, "sch-1")
        XCTAssertEqual(saved.time, "08:15")
        XCTAssertFalse(saved.enabled)
        XCTAssertTrue(saved.once)
    }

    func testSkipSendsTheOccurrenceTime() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/v1/schedules/sch-1/skip")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer schedule-secret")
            let body = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(json["at"] as? String, "2026-12-30T07:30:00.000Z")
            return HTTPResponse(status: 204, data: Data())
        }
        let at = ISO8601DateFormatter().date(from: "2026-12-30T07:30:00Z")!
        try await makeClient(transport).skip(id: "sch-1", at: at)
    }

    func testDeleteSendsDeleteRequest() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "DELETE")
            XCTAssertEqual(request.url?.path, "/v1/schedules/sch-1")
            XCTAssertNil(request.httpBody)
            return HTTPResponse(status: 204, data: Data())
        }
        try await makeClient(transport).delete(id: "sch-1")
        let recorded = await transport.recordedRequests()
        XCTAssertEqual(recorded.count, 1)
    }

    func testBadRequestShowsTheFailureReason() async {
        let client = makeClient(RecordingTransport { _ in
            HTTPResponse(status: 400, data: Data("Invalid schedule".utf8))
        })
        await assertFailure("Invalid schedule") { _ = try await client.create(self.draft()) }
        await assertFailure("Invalid schedule") { _ = try await client.update(id: "sch-1", draft: self.draft()) }
        await assertFailure("Invalid schedule") { try await client.delete(id: "sch-1") }
    }

    func testUnauthorizedSaysTheSecretWasRejected() async {
        let client = makeClient(RecordingTransport { _ in
            HTTPResponse(status: 401, data: Data("Unauthorized".utf8))
        })
        await assertFailure("The schedule server rejected the secret") { _ = try await client.snapshot() }
        await assertFailure("The schedule server rejected the secret") { _ = try await client.create(self.draft()) }
        await assertFailure("The schedule server rejected the secret") { try await client.delete(id: "sch-1") }
    }

    func testScheduleTimeValidation() {
        for valid in ["00:00", "07:30", "12:05", "23:59"] {
            XCTAssertTrue(ScheduleTime.isValid(valid), valid)
        }
        for invalid in ["", "7:30", "24:00", "07:60", "07-30", "07:30 ", "ab:cd", "０７:３０"] {
            XCTAssertFalse(ScheduleTime.isValid(invalid), invalid)
        }
    }

    func testScheduleTimeSanitizeKeepsDigitsAndColon() {
        XCTAssertEqual(ScheduleTime.sanitize("07:30"), "07:30")
        XCTAssertEqual(ScheduleTime.sanitize("0730"), "07:30")
        XCTAssertEqual(ScheduleTime.sanitize("7a:3b0"), "07:30")
        XCTAssertEqual(ScheduleTime.sanitize("99:99"), "23:59")
        XCTAssertEqual(ScheduleTime.sanitize("abc"), "")
        XCTAssertEqual(ScheduleTime.sanitize("1"), "1")
        XCTAssertEqual(ScheduleTime.sanitize("12"), "12")
        XCTAssertEqual(ScheduleTime.sanitize("123"), "12:3")
    }

    func testScheduleTimeAddsAColonAfterTheSecondHourDigit() {
        XCTAssertEqual(ScheduleTime.formatInput(previous: "", next: "0"), "0")
        XCTAssertEqual(ScheduleTime.formatInput(previous: "0", next: "03"), "03:")
        XCTAssertEqual(ScheduleTime.formatInput(previous: "03:", next: "03:1"), "03:1")
        XCTAssertEqual(ScheduleTime.formatInput(previous: "03:1", next: "03:15"), "03:15")
        XCTAssertEqual(ScheduleTime.formatInput(previous: "", next: "0730"), "07:30")
    }

    func testScheduleTimeBackspaceFromTheFirstMinuteDigitRemovesTheColonAndMinuteDigit() {
        XCTAssertEqual(ScheduleTime.formatInput(previous: "03:1", next: "03:"), "03")
        XCTAssertEqual(ScheduleTime.formatInput(previous: "03:", next: "03"), "03")
        XCTAssertEqual(ScheduleTime.formatInput(previous: "03:15", next: "03:1"), "03:1")
    }

    private func makeClient(_ transport: any HTTPTransport) -> ScheduleClient {
        ScheduleClient(
            baseURL: URL(string: "https://scheduler.example.test")!,
            secret: "schedule-secret",
            transport: transport
        )
    }

    private func draft(time: String = "07:30", enabled: Bool = true) -> ScheduleDraft {
        ScheduleDraft(routineId: "routine-1", routineName: "Lamp on", time: time, days: [], timeZone: "Europe/London", enabled: enabled)
    }

    private func assertFailure(_ message: String, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("Expected an error")
        } catch let error as UserFacingError {
            XCTAssertEqual(error.message, message)
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testNetworkFailureUsesTheScheduleServerMessage() async {
        let client = ScheduleClient(
            baseURL: URL(string: "https://scheduler.example.test")!,
            secret: "schedule-secret",
            transport: ThrowingTransport()
        )
        do {
            _ = try await client.snapshot()
            XCTFail("Expected an error")
        } catch let error as UserFacingError {
            XCTAssertEqual(error.message, "Could not reach the schedule server")
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }
}
