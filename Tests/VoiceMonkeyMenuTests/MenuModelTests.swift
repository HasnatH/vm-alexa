import XCTest
@testable import VoiceMonkeyCore

@MainActor
final class MenuModelTests: XCTestCase {
    func testSavingATokenLetsTheNextReloadReachTheAPI() async {
        let store = MemoryTokenStore()
        let transport = SequenceTransport(steps: [
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"success":true,"data":[
                  {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
                ]}
                """.utf8))
            }
        ])
        let model = MenuModel(tokens: store, makeTransport: { transport }, preferencesDefaults: isolatedDefaults())
        await model.reload()
        XCTAssertEqual(model.phase, .missingToken)
        XCTAssertFalse(model.hasSavedToken)

        XCTAssertNil(model.saveToken("  secret  "))
        XCTAssertEqual(store.load(), "secret")
        XCTAssertTrue(model.hasSavedToken)
        await model.reload()
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.rows.first?.name, "First plug")
        let recorded = await transport.recordedRequests()
        XCTAssertEqual(recorded.first?.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
    }

    func testClearTokenRemovesItAndTheNextReloadAsksForAToken() async {
        let store = MemoryTokenStore("secret")
        let model = MenuModel(tokens: store, makeTransport: { SequenceTransport(steps: []) }, preferencesDefaults: isolatedDefaults())
        XCTAssertNil(model.clearToken())
        XCTAssertNil(store.load())
        XCTAssertFalse(model.hasSavedToken)
        await model.reload()
        XCTAssertEqual(model.phase, .missingToken)
        XCTAssertTrue(model.rows.isEmpty)
        XCTAssertTrue(model.managedRoutines.isEmpty)
    }

    func testBlankTokenDoesNotReplaceASavedToken() {
        let store = MemoryTokenStore("secret")
        let model = MenuModel(tokens: store, makeTransport: { SequenceTransport(steps: []) }, preferencesDefaults: isolatedDefaults())
        XCTAssertEqual(model.saveToken("   "), "Enter an API token")
        XCTAssertEqual(store.load(), "secret")
    }

    func testMissingToken() async {
        let transport = SequenceTransport(steps: [])
        let model = MenuModel(tokens: MemoryTokenStore("  "), makeTransport: { transport }, preferencesDefaults: isolatedDefaults())
        await model.reload()
        XCTAssertEqual(model.phase, .missingToken)
        let recorded = await transport.recordedRequests()
        XCTAssertTrue(recorded.isEmpty)
    }

    func testFailedRefreshKeepsLoadedRoutines() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let transport = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8)) },
            { _ in throw URLError(.cannotConnectToHost) }
        ])
        let triggeredAt = sampleDate()
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, now: { triggeredAt }, preferencesDefaults: isolatedDefaults())
        await model.reload()
        await model.trigger(id: "vm-first-plug-fifteen-minutes-j5d94")
        await model.reload()
        XCTAssertEqual(model.banner, "Could not refresh")
        XCTAssertEqual(model.rows, [
            RoutineRow(
                id: "vm-first-plug-fifteen-minutes-j5d94",
                name: "First plug",
                status: .success("Sent to Alexa"),
                lastTriggered: triggeredAt
            )
        ])
    }

    func testRefreshRenamesRoutineWithoutClearingStatus() async {
        let original = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let renamed = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"Porch plug","capability":"routines"}
        ]}
        """.utf8)
        let triggered = Data(#"{"success":true,"data":"OK"}"#.utf8)
        let transport = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: original) },
            { _ in HTTPResponse(status: 200, data: triggered) },
            { _ in HTTPResponse(status: 200, data: renamed) }
        ])
        let triggeredAt = sampleDate()
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, now: { triggeredAt }, preferencesDefaults: isolatedDefaults())
        await model.reload()
        await model.trigger(id: "vm-first-plug-fifteen-minutes-j5d94")
        await model.reload()
        XCTAssertNil(model.banner)
        XCTAssertEqual(model.rows, [
            RoutineRow(
                id: "vm-first-plug-fifteen-minutes-j5d94",
                name: "Porch plug",
                status: .success("Sent to Alexa"),
                lastTriggered: triggeredAt
            )
        ])
    }

    func testFirstLoadFailureShowsTheAPIMessage() async {
        let transport = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 401, data: Data(#"{"error":"UNAUTHORIZED"}"#.utf8)) }
        ])
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, preferencesDefaults: isolatedDefaults())
        await model.reload()
        XCTAssertEqual(model.phase, .failed("API token was rejected"))
        XCTAssertTrue(model.rows.isEmpty)
    }

    func testSecondClickWhileTriggerIsInFlightDoesNothing() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let transport = GateTransport(devices: devices)
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, preferencesDefaults: isolatedDefaults())
        await model.reload()

        let first = Task { await model.trigger(id: "vm-first-plug-fifteen-minutes-j5d94") }
        let started = await transport.waitUntilTriggerStarted()
        XCTAssertTrue(started)
        await model.trigger(id: "vm-first-plug-fifteen-minutes-j5d94")
        await transport.releaseTrigger()
        await first.value

        let triggerCount = await transport.triggerCount
        XCTAssertEqual(triggerCount, 1)
        XCTAssertEqual(
            model.rows.first?.status,
            .success("Sent to Alexa")
        )
    }

    func testClosingThePanelClearsTheAcceptedMessageAndKeepsLastTriggered() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let triggeredAt = sampleDate()
        let transport = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8)) },
            { _ in HTTPResponse(status: 200, data: devices) }
        ])
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, now: { triggeredAt }, preferencesDefaults: isolatedDefaults())
        await model.reload()
        await model.trigger(id: "vm-first-plug-fifteen-minutes-j5d94")
        model.clearAcceptedStatus()
        await model.reload()
        XCTAssertEqual(model.rows.first?.status, .idle)
        XCTAssertEqual(model.rows.first?.lastTriggered, triggeredAt)
    }

    func testReloadShowsStoredLastTriggered() async {
        let triggeredAt = sampleDate()
        let history = TriggerHistory(dates: ["vm-first-plug-fifteen-minutes-j5d94": triggeredAt])
        let transport = SequenceTransport(steps: [
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"success":true,"data":[
                  {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
                ]}
                """.utf8))
            }
        ])
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, history: history, preferencesDefaults: isolatedDefaults())
        await model.reload()
        XCTAssertEqual(model.rows.first?.lastTriggered, triggeredAt)
        XCTAssertEqual(
            TriggerTimeFormat.lastTriggered(triggeredAt, calendar: gmtCalendar()),
            "Last triggered: 11th Dec 2026 10:42"
        )
    }

    func testFailedTriggerDoesNotRecordLastTriggered() async {
        let transport = SequenceTransport(steps: [
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"success":true,"data":[
                  {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
                ]}
                """.utf8))
            },
            { _ in HTTPResponse(status: 500, data: Data(#"{"error":"ALEXA_TRIGGER_FAILED"}"#.utf8)) }
        ])
        var saved = false
        let history = TriggerHistory(persist: { _ in saved = true })
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, history: history, preferencesDefaults: isolatedDefaults())
        await model.reload()
        await model.trigger(id: "vm-first-plug-fifteen-minutes-j5d94")
        XCTAssertNil(model.rows.first?.lastTriggered)
        XCTAssertFalse(saved)
    }

    func testHiddenRoutineCanStillBeTriggeredFromTheDock() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"hidden-plug","name":"Hidden plug","capability":"routines"}
        ]}
        """.utf8)
        let defaults = isolatedDefaults()
        RoutinePreferences.save([
            RoutinePreference(id: "hidden-plug", nickname: "", visibleInMenu: false, order: 0)
        ], to: defaults)
        let transport = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8)) }
        ])
        let model = MenuModel(tokens: MemoryTokenStore("token"), makeTransport: { transport }, preferencesDefaults: defaults)
        await model.reload()
        XCTAssertTrue(model.rows.isEmpty)
        XCTAssertEqual(model.dockRows.map(\.id), ["hidden-plug"])
        await model.trigger(id: "hidden-plug")
        XCTAssertEqual(model.dockRows.first?.status, .success("Sent to Alexa"))
    }

    func testOrdinalDays() {
        let calendar = gmtCalendar()
        let cases = [
            (1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"),
            (11, "11th"), (12, "12th"), (13, "13th"),
            (21, "21st"), (22, "22nd"), (23, "23rd")
        ]
        for (day, ordinal) in cases {
            let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 9, minute: 5))!
            XCTAssertEqual(
                TriggerTimeFormat.lastTriggered(date, calendar: calendar),
                "Last triggered: \(ordinal) Dec 2026 09:05"
            )
        }
    }

    func testMenuHidesARoutineAndUsesItsNickname() async {
        let defaults = UserDefaults(suiteName: "menu-prefs-\(UUID().uuidString)")!
        RoutinePreferences.save([
            RoutinePreference(id: "hidden", nickname: "", visibleInMenu: false, order: 0),
            RoutinePreference(id: "shown", nickname: "Porch", visibleInMenu: true, order: 1)
        ], to: defaults)
        let transport = SequenceTransport(steps: [
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"success":true,"data":[
                  {"id":"shown","name":"First plug","capability":"routines"},
                  {"id":"hidden","name":"Hidden plug","capability":"routines"}
                ]}
                """.utf8))
            }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { transport },
            preferencesDefaults: defaults
        )
        await model.reload()
        XCTAssertEqual(model.rows.map(\.id), ["shown"])
        XCTAssertEqual(model.rows.first?.name, "Porch")
        XCTAssertEqual(model.managedRoutines.map(\.id), ["hidden", "shown"])
    }

    func testSavingRoutinePreferencesUpdatesMenuRowsWithoutReload() async {
        let transport = SequenceTransport(steps: [
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"success":true,"data":[
                  {"id":"first","name":"First plug","capability":"routines"},
                  {"id":"second","name":"Second plug","capability":"routines"}
                ]}
                """.utf8))
            }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { transport },
            preferencesDefaults: isolatedDefaults()
        )
        await model.reload()
        XCTAssertEqual(model.rows.map(\.id), ["first", "second"])
        XCTAssertEqual(model.rows.map(\.name), ["First plug", "Second plug"])

        var routines = model.managedRoutines
        routines[0].nickname = "Porch"
        routines[1].visibleInMenu = false
        routines.swapAt(0, 1)
        model.saveRoutinePreferences(routines)

        XCTAssertEqual(model.managedRoutines.map(\.id), ["second", "first"])
        XCTAssertEqual(model.rows.map(\.id), ["first"])
        XCTAssertEqual(model.rows.map(\.name), ["Porch"])
        let recorded = await transport.recordedRequests()
        XCTAssertEqual(recorded.count, 1)
    }

    func testScheduleSyncUpdatesLastTriggeredAndDoesNotTrigger() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"shown","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { request in
                XCTAssertEqual(request.url?.path, "/devices")
                return HTTPResponse(status: 200, data: devices)
            }
        ])
        let ranAt = sampleDate()
        let scheduleTransport = RecordingTransport { request in
            XCTAssertEqual(request.url?.path, "/v1/snapshot")
            XCTAssertNotEqual(request.url?.host, "api-v3.voicemonkey.io")
            let stamp = ISO8601DateFormatter().string(from: ranAt)
            return HTTPResponse(status: 200, data: Data("""
            {"schedules":[{"id":"sch-1","routineId":"shown","routineName":"First plug","time":"10:42","days":["fri"],"timeZone":"GMT","enabled":true,"once":false}],
             "upcoming":[{"scheduleId":"sch-1","routineId":"shown","routineName":"First plug","at":"\(stamp)"}],
             "runs":[{"id":"run-1","routineId":"shown","routineName":"First plug","at":"\(stamp)","result":"Sent to Alexa"}]}
            """.utf8))
        }
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: ScheduleSettings(
                defaults: UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!,
                secrets: MemoryTokenStore("schedule-secret")
            ),
            makeScheduleTransport: { scheduleTransport }
        )
        XCTAssertFalse(model.scheduleServerConfigured)
        XCTAssertNil(model.saveScheduleServer(address: "https://scheduler.example.test", secret: "schedule-secret"))
        XCTAssertTrue(model.scheduleServerConfigured)
        await model.reload()
        await model.refreshSchedules()
        XCTAssertEqual(model.rows.first?.lastTriggered, ranAt)
        XCTAssertEqual(model.rows.first?.nextRun, ranAt)
        let voiceRequests = await voice.recordedRequests()
        XCTAssertEqual(voiceRequests.map { $0.url?.path }, ["/devices"])
    }

    func testFailedScheduleRefreshKeepsLastLoadedListsAndBannerText() async {
        let ranAt = sampleDate()
        let stamp = ISO8601DateFormatter().string(from: ranAt)
        let snapshot = Data("""
        {"schedules":[{"id":"sch-1","routineId":"shown","routineName":"First plug","time":"10:42","days":["fri"],"timeZone":"GMT","enabled":true,"once":false}],
         "upcoming":[{"scheduleId":"sch-1","routineId":"shown","routineName":"First plug","at":"\(stamp)"}],
         "runs":[{"id":"run-1","routineId":"shown","routineName":"First plug","at":"\(stamp)","result":"Sent to Alexa"}]}
        """.utf8)
        let scheduleTransport = SequenceTransport(steps: [
            { request in
                XCTAssertEqual(request.url?.path, "/v1/snapshot")
                XCTAssertNotEqual(request.url?.host, "api-v3.voicemonkey.io")
                return HTTPResponse(status: 200, data: snapshot)
            },
            { request in
                XCTAssertEqual(request.url?.path, "/v1/snapshot")
                XCTAssertNotEqual(request.url?.host, "api-v3.voicemonkey.io")
                throw URLError(.cannotConnectToHost)
            }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: ScheduleSettings(
                defaults: UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!,
                secrets: MemoryTokenStore("schedule-secret")
            ),
            makeScheduleTransport: { scheduleTransport }
        )
        XCTAssertNil(model.saveScheduleServer(address: "https://scheduler.example.test", secret: "schedule-secret"))
        await model.refreshSchedules()
        XCTAssertNil(model.scheduleBanner)
        XCTAssertEqual(model.schedules.map(\.id), ["sch-1"])
        XCTAssertEqual(model.upcoming.map(\.scheduleId), ["sch-1"])
        XCTAssertEqual(model.recentRuns.map(\.id), ["run-1"])

        await model.refreshSchedules()
        XCTAssertEqual(model.scheduleBanner, "Could not reach the schedule server")
        XCTAssertEqual(model.schedules.map(\.id), ["sch-1"])
        XCTAssertEqual(model.upcoming.map(\.scheduleId), ["sch-1"])
        XCTAssertEqual(model.recentRuns.map(\.id), ["run-1"])
        let recorded = await scheduleTransport.recordedRequests()
        XCTAssertEqual(recorded.map { $0.url?.path }, ["/v1/snapshot", "/v1/snapshot"])
        XCTAssertFalse(recorded.contains { $0.url?.host == "api-v3.voicemonkey.io" })
    }

    func testRejectedScheduleSecretShowsOnTheScheduleBanner() async {
        let scheduleTransport = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 401, data: Data("Unauthorized".utf8)) }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )

        await model.refreshSchedules()

        XCTAssertEqual(model.scheduleBanner, "The schedule server rejected the secret")
    }

    func testNextFormat() {
        let calendar = gmtCalendar()
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 1, minute: 48))!
        XCTAssertEqual(TriggerTimeFormat.next(date, calendar: calendar), "Next: 11th Dec 2026 01:48")
    }

    func testEmptyScheduleSecretKeepsTheSavedSecret() {
        let secrets = MemoryTokenStore()
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: ScheduleSettings(
                defaults: UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!,
                secrets: secrets
            )
        )
        XCTAssertFalse(model.hasSavedScheduleSecret)
        XCTAssertEqual(
            model.saveScheduleServer(
                address: "https://scheduler.example.test",
                secret: ""
            ),
            "Enter the schedule server secret"
        )
        XCTAssertNil(model.saveScheduleServer(
            address: "https://scheduler.example.test",
            secret: "schedule-secret"
        ))
        XCTAssertTrue(model.hasSavedScheduleSecret)
        XCTAssertNil(model.saveScheduleServer(
            address: "https://scheduler.example.test",
            secret: "   "
        ))
        XCTAssertEqual(secrets.load(), "schedule-secret")
        XCTAssertTrue(model.scheduleServerConfigured)
    }

    func testResetScheduleServerRemovesTheAddressAndSecretAndStopsScheduleLoads() async {
        let secrets = MemoryTokenStore("schedule-secret")
        let defaults = UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!
        defaults.set("https://scheduler.example.test", forKey: ScheduleSettings.addressKey)
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: ScheduleSettings(defaults: defaults, secrets: secrets)
        )
        XCTAssertTrue(model.scheduleServerConfigured)
        XCTAssertTrue(model.canResetScheduleServer)
        XCTAssertNil(model.resetScheduleServer())
        XCTAssertFalse(model.hasSavedScheduleSecret)
        XCTAssertFalse(model.scheduleServerConfigured)
        XCTAssertFalse(model.canResetScheduleServer)
        XCTAssertEqual(model.scheduleServerAddress, "")
        XCTAssertNil(secrets.load())
        XCTAssertNil(defaults.string(forKey: ScheduleSettings.addressKey))
        await model.refreshSchedules()
        XCTAssertTrue(model.schedules.isEmpty)
    }

    func testRefreshSchedulesPicksUpASecretThatWasMissingAtLaunch() async {
        let secrets = MemoryTokenStore()
        let defaults = UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!
        defaults.set(
            "https://scheduler.example.test",
            forKey: ScheduleSettings.addressKey
        )
        let scheduleTransport = RecordingTransport { request in
            XCTAssertEqual(request.url?.path, "/v1/snapshot")
            return HTTPResponse(status: 200, data: Data("""
            {"schedules":[],"upcoming":[],"runs":[]}
            """.utf8))
        }
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: ScheduleSettings(defaults: defaults, secrets: secrets),
            makeScheduleTransport: { scheduleTransport }
        )
        XCTAssertFalse(model.scheduleServerConfigured)

        secrets.save("schedule-secret")
        await model.refreshSchedules()

        XCTAssertTrue(model.scheduleServerConfigured)
        XCTAssertNil(model.scheduleBanner)
        let recorded = await scheduleTransport.recordedRequests()
        XCTAssertEqual(recorded.map { $0.url?.path }, ["/v1/snapshot"])
    }

    func testClearTransientMessagesRemovesBannersAndKeepsLoadedLists() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in throw URLError(.cannotConnectToHost) }
        ])
        let scheduleTransport = SequenceTransport(steps: [
            { _ in throw URLError(.cannotConnectToHost) }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.reload()
        await model.refreshSchedules()
        XCTAssertEqual(model.banner, "Could not refresh")
        XCTAssertEqual(model.scheduleBanner, "Could not reach the schedule server")
        XCTAssertEqual(model.rows.map(\.name), ["First plug"])

        model.clearTransientMessages()

        XCTAssertNil(model.banner)
        XCTAssertNil(model.scheduleBanner)
        XCTAssertFalse(model.isChecking)
        XCTAssertEqual(model.rows.map(\.name), ["First plug"])
        XCTAssertEqual(model.managedRoutines.map(\.voiceMonkeyName), ["First plug"])
    }

    func testRefreshVisibleSurfacesClearsTheOldScheduleBannerBeforeTheNewCheckFinishes() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in HTTPResponse(status: 200, data: devices) }
        ])
        let scheduleTransport = SequenceTransport(steps: [
            { _ in throw URLError(.cannotConnectToHost) },
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"schedules":[],"upcoming":[],"runs":[]}
                """.utf8))
            }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.refreshSchedules()
        XCTAssertEqual(model.scheduleBanner, "Could not reach the schedule server")

        await model.refreshVisibleSurfaces()

        XCTAssertNil(model.banner)
        XCTAssertNil(model.scheduleBanner)
        XCTAssertFalse(model.isChecking)
        XCTAssertEqual(model.rows.map(\.name), ["First plug"])
        let recorded = await scheduleTransport.recordedRequests()
        XCTAssertEqual(recorded.count, 2)
    }

    func testRefreshVisibleSurfacesShowsAFreshScheduleFailure() async {
        let devices = Data("""
        {"success":true,"data":[
          {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
        ]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in HTTPResponse(status: 200, data: devices) }
        ])
        let scheduleTransport = SequenceTransport(steps: [
            { _ in
                HTTPResponse(status: 200, data: Data("""
                {"schedules":[{"id":"sch-1","routineId":"vm-first-plug-fifteen-minutes-j5d94","routineName":"First plug","time":"10:42","days":["fri"],"timeZone":"GMT","enabled":true,"once":false}],"upcoming":[],"runs":[]}
                """.utf8))
            },
            { _ in throw URLError(.cannotConnectToHost) }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.refreshSchedules()
        XCTAssertNil(model.scheduleBanner)
        XCTAssertEqual(model.schedules.map(\.id), ["sch-1"])

        model.clearTransientMessages()
        await model.refreshVisibleSurfaces()

        XCTAssertEqual(model.scheduleBanner, "Could not reach the schedule server")
        XCTAssertEqual(model.schedules.map(\.id), ["sch-1"])
        XCTAssertFalse(model.isChecking)
    }

    func testManualHistoryKeepsFiveHundredRuns() {
        let history = TriggerHistory()
        for index in 0..<501 {
            history.recordManual(
                HistoryRow(
                    id: "run-\(index)",
                    routineId: "shown",
                    routineName: "First plug",
                    at: Date(timeIntervalSince1970: TimeInterval(index)),
                    result: "Sent to Alexa",
                    scheduled: false
                )
            )
        }
        XCTAssertEqual(history.manualHistory().count, 500)
        XCTAssertEqual(history.manualHistory().first?.id, "run-500")
        XCTAssertEqual(history.manualHistory().last?.id, "run-1")
    }

    func testHistoryFilterLeavesHomeRecentUnfiltered() async {
        let history = TriggerHistory()
        history.recordManual(
            HistoryRow(id: "a", routineId: "keep", routineName: "Keep", at: Date(timeIntervalSince1970: 2), result: "Sent to Alexa", scheduled: false)
        )
        history.recordManual(
            HistoryRow(id: "b", routineId: "other", routineName: "Other", at: Date(timeIntervalSince1970: 1), result: "Sent to Alexa", scheduled: false)
        )
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            history: history,
            preferencesDefaults: isolatedDefaults()
        )
        model.setHistoryRoutineFilter("keep")
        XCTAssertEqual(model.historyRows.map(\.id), ["a"])
        XCTAssertEqual(model.allHistoryRows.map(\.id), ["a", "b"])
    }

    func testHistoryDateFilterAndClear() async {
        let calendar = Calendar(identifier: .gregorian)
        let older = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!
        let newer = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!
        let history = TriggerHistory()
        history.recordManual(
            HistoryRow(id: "new", routineId: "keep", routineName: "Keep", at: newer, result: "Sent to Alexa", scheduled: false)
        )
        history.recordManual(
            HistoryRow(id: "old", routineId: "keep", routineName: "Keep", at: older, result: "Sent to Alexa", scheduled: false)
        )
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            history: history,
            preferencesDefaults: isolatedDefaults()
        )
        model.setHistoryDateFilter(from: older, to: older)
        XCTAssertEqual(model.historyRows.map(\.id), ["old"])
        model.clearHistoryFilters()
        XCTAssertEqual(model.historyRows.map(\.id), ["new", "old"])
        XCTAssertNil(model.historyRoutineId)
        XCTAssertNil(model.historyFrom)
        XCTAssertNil(model.historyTo)
    }

    func testLoadingSunSchedulesSeedsEmptyLocation() async {
        let devices = Data("""
        {"success":true,"data":[{"id":"shown","name":"First plug","capability":"routines"}]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) }
        ])
        let scheduleTransport = RecordingTransport { _ in
            HTTPResponse(status: 200, data: Data("""
            {"schedules":[{"id":"sch-1","routineId":"shown","routineName":"First plug","time":"07:42","days":["mon"],"timeZone":"Europe/London","enabled":true,"once":false,"kind":"sunrise","placeName":"London","latitude":51.5074,"longitude":-0.1278}],"upcoming":[],"runs":[]}
            """.utf8))
        }
        let defaults = isolatedDefaults()
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            preferencesDefaults: defaults,
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.refreshSchedules()
        let location = LocationSettings(defaults: defaults)
        XCTAssertTrue(location.isSet)
        XCTAssertEqual(location.placeName, "London")
        XCTAssertEqual(location.timeZone, "Europe/London")
    }

    func testManualSuccessAppearsInHistoryWithoutClockFlag() async {
        let devices = Data("""
        {"success":true,"data":[{"id":"shown","name":"First plug","capability":"routines"}]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { request in
                XCTAssertEqual(request.url?.path, "/trigger")
                return HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8))
            }
        ])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            history: TriggerHistory(),
            preferencesDefaults: isolatedDefaults()
        )
        await model.reload()
        await model.trigger(id: "shown")
        XCTAssertEqual(model.historyRows.first?.scheduled, false)
        XCTAssertEqual(model.rows.first?.lastTriggeredBySchedule, false)
    }

    func testExistingLastTriggeredPicksUpTheScheduleClock() async {
        let ranAt = sampleDate()
        let stamp = ISO8601DateFormatter().string(from: ranAt)
        let devices = Data("""
        {"success":true,"data":[{"id":"shown","name":"First plug","capability":"routines"}]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) }
        ])
        let scheduleTransport = RecordingTransport { _ in
            HTTPResponse(status: 200, data: Data("""
            {"schedules":[],"upcoming":[],
             "runs":[{"id":"run-1","routineId":"shown","routineName":"First plug","at":"\(stamp)","result":"Sent to Alexa"}]}
            """.utf8))
        }
        let history = TriggerHistory(dates: ["shown": ranAt])
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            history: history,
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.refreshSchedules()
        XCTAssertEqual(model.rows.first?.lastTriggeredBySchedule, true)
    }

    func testScheduledSuccessMarksLastTriggeredAsScheduled() async {
        let ranAt = sampleDate()
        let stamp = ISO8601DateFormatter().string(from: ranAt)
        let devices = Data("""
        {"success":true,"data":[{"id":"shown","name":"First plug","capability":"routines"}]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) }
        ])
        let scheduleTransport = RecordingTransport { _ in
            HTTPResponse(status: 200, data: Data("""
            {"schedules":[{"id":"sch-1","routineId":"shown","routineName":"First plug","time":"10:42","days":["fri"],"timeZone":"GMT","enabled":true,"once":false}],
             "upcoming":[{"scheduleId":"sch-1","routineId":"shown","routineName":"First plug","at":"\(stamp)"}],
             "runs":[{"id":"run-1","routineId":"shown","routineName":"First plug","at":"\(stamp)","result":"Sent to Alexa"}]}
            """.utf8))
        }
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            history: TriggerHistory(),
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.refreshSchedules()
        XCTAssertEqual(model.rows.first?.lastTriggeredBySchedule, true)
        XCTAssertEqual(model.historyRows.first?.scheduled, true)
    }

    func testLaterManualClickClearsTheScheduleClock() async {
        let ranAt = sampleDate()
        let stamp = ISO8601DateFormatter().string(from: ranAt)
        let later = ranAt.addingTimeInterval(60)
        let devices = Data("""
        {"success":true,"data":[{"id":"shown","name":"First plug","capability":"routines"}]}
        """.utf8)
        let voice = SequenceTransport(steps: [
            { _ in HTTPResponse(status: 200, data: devices) },
            { _ in HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8)) }
        ])
        let scheduleTransport = RecordingTransport { _ in
            HTTPResponse(status: 200, data: Data("""
            {"schedules":[],"upcoming":[],
             "runs":[{"id":"run-1","routineId":"shown","routineName":"First plug","at":"\(stamp)","result":"Sent to Alexa"}]}
            """.utf8))
        }
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { voice },
            history: TriggerHistory(),
            now: { later },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.reload()
        await model.refreshSchedules()
        XCTAssertEqual(model.rows.first?.lastTriggeredBySchedule, true)
        await model.trigger(id: "shown")
        XCTAssertEqual(model.rows.first?.lastTriggeredBySchedule, false)
    }

    func testSkipNextCallsTheSkipEndpointForTheNextRun() async {
        let stamp = "2026-12-30T07:30:00.000Z"
        let scheduleTransport = RecordingTransport { request in
            if request.url?.path == "/v1/snapshot" {
                return HTTPResponse(status: 200, data: Data("""
                {"schedules":[{"id":"sch-1","routineId":"shown","routineName":"First plug","time":"07:30","days":["wed"],"timeZone":"UTC","enabled":true,"once":false}],
                 "upcoming":[{"scheduleId":"sch-1","routineId":"shown","routineName":"First plug","at":"\(stamp)"}],
                 "runs":[]}
                """.utf8))
            }
            XCTAssertEqual(request.url?.path, "/v1/schedules/sch-1/skip")
            return HTTPResponse(status: 204, data: Data())
        }
        let model = MenuModel(
            tokens: MemoryTokenStore("token"),
            makeTransport: { SequenceTransport(steps: []) },
            preferencesDefaults: isolatedDefaults(),
            scheduleSettings: configuredScheduleSettings(),
            makeScheduleTransport: { scheduleTransport }
        )
        await model.refreshSchedules()
        let failure = await model.skipNext(scheduleId: "sch-1")
        XCTAssertNil(failure)
    }

    func testUpcomingAndRecentStampOmitsMenuPrefixes() {
        let calendar = gmtCalendar()
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 1, minute: 48))!
        let stamp = TriggerTimeFormat.stamp(date, calendar: calendar)
        XCTAssertEqual(stamp, "11th Dec 2026 01:48")
        XCTAssertEqual(TriggerTimeFormat.day(date, calendar: calendar), "11th Dec 2026")
        XCTAssertFalse(stamp.contains("Next:"))
        XCTAssertFalse(stamp.contains("Last triggered:"))
        XCTAssertEqual(TriggerTimeFormat.next(date, calendar: calendar), "Next: 11th Dec 2026 01:48")
        XCTAssertEqual(
            TriggerTimeFormat.lastTriggered(date, calendar: calendar),
            "Last triggered: 11th Dec 2026 01:48"
        )
    }

    private func isolatedDefaults() -> UserDefaults {
        UserDefaults(suiteName: "menu-model-\(UUID().uuidString)")!
    }

    private func configuredScheduleSettings() -> ScheduleSettings {
        let defaults = UserDefaults(suiteName: "schedule-\(UUID().uuidString)")!
        defaults.set(
            "https://scheduler.example.test",
            forKey: ScheduleSettings.addressKey
        )
        return ScheduleSettings(
            defaults: defaults,
            secrets: MemoryTokenStore("schedule-secret")
        )
    }

    private func sampleDate() -> Date {
        gmtCalendar().date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10, minute: 42))!
    }

    private func gmtCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
}

actor SequenceTransport: HTTPTransport {
    private var steps: [(URLRequest) throws -> HTTPResponse]
    private var stored: [URLRequest] = []

    init(steps: [(URLRequest) throws -> HTTPResponse]) {
        self.steps = steps
    }

    func recordedRequests() -> [URLRequest] {
        stored
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        stored.append(request)
        guard !steps.isEmpty else {
            throw URLError(.badServerResponse)
        }
        return try steps.removeFirst()(request)
    }
}

actor GateTransport: HTTPTransport {
    private let devices: Data
    private var triggerHits = 0
    private var release: CheckedContinuation<Void, Never>?

    var triggerCount: Int { triggerHits }

    init(devices: Data) {
        self.devices = devices
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        if request.url?.path == "/devices" {
            return HTTPResponse(status: 200, data: devices)
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            release = continuation
            triggerHits += 1
        }
        return HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8))
    }

    func waitUntilTriggerStarted() async -> Bool {
        for _ in 0..<50 {
            if triggerHits > 0 { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return triggerHits > 0
    }

    func releaseTrigger() {
        let pending = release
        release = nil
        pending?.resume()
    }
}
