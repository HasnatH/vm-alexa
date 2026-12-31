import XCTest
@testable import VoiceMonkeyCore

final class ScheduleServerSetupTests: XCTestCase {
    func testDeployOutputYieldsTheWorkersDevURL() {
        let output = """
        Uploaded voice-monkey-scheduler
        Published voice-monkey-scheduler
          https://voice-monkey-scheduler.example.workers.dev
        Current Version ID: 123
        """
        XCTAssertEqual(
            ScheduleServerSetup.workerURL(fromDeployOutput: output),
            "https://voice-monkey-scheduler.example.workers.dev"
        )
    }

    func testDeployOutputIgnoresUnrelatedLinks() {
        let output = """
        See https://developers.cloudflare.com/workers
        https://voice-monkey-scheduler.demo.workers.dev
        """
        XCTAssertEqual(
            ScheduleServerSetup.workerURL(fromDeployOutput: output),
            "https://voice-monkey-scheduler.demo.workers.dev"
        )
    }

    func testD1ListJSONFindsTheNamedDatabase() {
        let json = """
        [
          {"uuid":"aaa","name":"other"},
          {"uuid":"bbb-ccc","name":"voice-monkey-schedules"}
        ]
        """
        XCTAssertEqual(
            ScheduleServerSetup.databaseID(named: "voice-monkey-schedules", inListJSON: json),
            "bbb-ccc"
        )
    }

    func testD1ListJSONReturnsNilWhenTheDatabaseIsMissing() {
        XCTAssertNil(
            ScheduleServerSetup.databaseID(named: "voice-monkey-schedules", inListJSON: "[]")
        )
    }

    func testPatchingWranglerConfigReplacesThePlaceholderID() {
        let original = """
        {
          "d1_databases": [
            {
              "binding": "DB",
              "database_name": "voice-monkey-schedules",
              "database_id": "REPLACE_WITH_YOUR_D1_DATABASE_ID"
            }
          ]
        }
        """
        let patched = ScheduleServerSetup.patchDatabaseID(in: original, databaseID: "new-id")
        XCTAssertTrue(patched.contains("\"database_id\": \"new-id\""))
        XCTAssertFalse(patched.contains("REPLACE_WITH_YOUR_D1_DATABASE_ID"))
    }

    func testPatchingWranglerConfigLeavesAnExistingMatchingIDUnchanged() {
        let original = """
        "database_id": "already-set"
        """
        XCTAssertEqual(
            ScheduleServerSetup.patchDatabaseID(in: original, databaseID: "already-set"),
            original
        )
    }

    func testSecretConfirmationRejectsBlankAndMismatch() {
        XCTAssertEqual(
            ScheduleServerSetup.confirmedSecret(secret: "  ", confirmation: "  "),
            .failure("Enter a schedule server secret")
        )
        XCTAssertEqual(
            ScheduleServerSetup.confirmedSecret(secret: "one", confirmation: "two"),
            .failure("The secrets do not match")
        )
        XCTAssertEqual(
            ScheduleServerSetup.confirmedSecret(secret: " same ", confirmation: "same"),
            .success("same")
        )
    }

    func testWhoamiJSONReportsLoggedIn() {
        XCTAssertTrue(ScheduleServerSetup.isLoggedIn(whoamiJSON: #"{"loggedIn":true}"#))
        XCTAssertFalse(ScheduleServerSetup.isLoggedIn(whoamiJSON: #"{"loggedIn":false}"#))
        XCTAssertFalse(ScheduleServerSetup.isLoggedIn(whoamiJSON: "not json"))
    }

    func testSetupProgressKeepsTheScriptStatusLines() {
        XCTAssertEqual(
            ScheduleServerSetup.progressMessage(from: "Installing Worker tools..."),
            "Installing Worker tools..."
        )
        XCTAssertEqual(
            ScheduleServerSetup.progressMessage(from: "Creating the schedule database..."),
            "Creating the schedule database..."
        )
        XCTAssertEqual(
            ScheduleServerSetup.progressMessage(from: "Saving Worker secrets..."),
            "Saving Worker secrets..."
        )
        XCTAssertEqual(
            ScheduleServerSetup.progressMessage(from: "Deploying the schedule server..."),
            "Deploying the schedule server..."
        )
        XCTAssertEqual(
            ScheduleServerSetup.progressMessage(from: "Checking the schedule server..."),
            "Checking the schedule server..."
        )
        XCTAssertNil(
            ScheduleServerSetup.progressMessage(from: "WORKER_URL=https://voice-monkey-scheduler.example.workers.dev")
        )
        XCTAssertNil(ScheduleServerSetup.progressMessage(from: "Uploaded voice-monkey-scheduler"))
        XCTAssertNil(ScheduleServerSetup.progressMessage(from: "NEED_LOGIN"))
    }

    func testMissingLocalWranglerConfigUsesTheExample() {
        XCTAssertEqual(
            ScheduleServerSetup.localWranglerConfig(existing: nil, example: "example-config"),
            "example-config"
        )
        XCTAssertEqual(
            ScheduleServerSetup.localWranglerConfig(existing: "", example: "example-config"),
            "example-config"
        )
        XCTAssertEqual(
            ScheduleServerSetup.localWranglerConfig(existing: "saved-config", example: "example-config"),
            "saved-config"
        )
    }

    func testExampleWranglerConfigKeepsThePlaceholderDatabaseID() throws {
        let example = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("scheduler/wrangler.jsonc.example")
        let text = try String(contentsOf: example, encoding: .utf8)
        XCTAssertTrue(text.contains("\"database_id\": \"REPLACE_WITH_YOUR_D1_DATABASE_ID\""))
    }

    func testGitignoreKeepsTheLocalWranglerConfigOutOfGit() throws {
        let gitignore = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(".gitignore")
        let lines = try String(contentsOf: gitignore, encoding: .utf8)
            .split(separator: "\n")
            .map(String.init)
        XCTAssertTrue(lines.contains("scheduler/wrangler.jsonc"))
        XCTAssertFalse(lines.contains("scheduler/wrangler.jsonc.example"))
    }

    func testSetupScriptCopiesTheExampleWranglerConfigWhenTheLocalFileIsMissing() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("setup-schedule-server.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        XCTAssertTrue(text.contains("wrangler.jsonc.example"))
        XCTAssertTrue(text.contains("ensure_wrangler_config"))
        let copy = try XCTUnwrap(text.range(of: "ensure_wrangler_config"))
        let database = try XCTUnwrap(text.range(of: "say \"Checking the schedule database...\""))
        XCTAssertLessThan(copy.lowerBound, database.lowerBound)
    }

    func testSetupScriptDeploysSecretsWithTheWorkerAndThenChecksTheServer() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("setup-schedule-server.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        let secrets = try XCTUnwrap(text.range(of: "say \"Saving Worker secrets...\""))
        let deploy = try XCTUnwrap(text.range(of: "say \"Deploying the schedule server...\""))
        let check = try XCTUnwrap(text.range(of: "say \"Checking the schedule server...\""))
        XCTAssertLessThan(secrets.lowerBound, deploy.lowerBound)
        XCTAssertLessThan(deploy.lowerBound, check.lowerBound)
        XCTAssertTrue(text.contains("wrangler deploy --secrets-file"))
        XCTAssertFalse(text.contains("wrangler secret put"))
        XCTAssertTrue(text.contains("The schedule server did not accept the secret"))
    }

    func testResetWarningSaysTheAddressAndSecretWillBothBeRemoved() {
        XCTAssertEqual(ScheduleServerSetup.resetWarningTitle, "Reset the schedule server?")
        XCTAssertEqual(
            ScheduleServerSetup.resetWarningMessage,
            "This removes the saved schedule server address and secret from this Mac. No address or secret will remain saved. Schedules will stop until you set the schedule server up again."
        )
    }

    func testOverwriteWarningAppearsWhenAScheduleServerIsAlreadySetUp() {
        XCTAssertEqual(
            ScheduleServerSetup.overwriteWarning(configured: true, address: "https://voice-monkey-scheduler.example.workers.dev", hasSecret: true),
            "A schedule server is already set up. Creating a new one will overwrite it."
        )
        XCTAssertEqual(
            ScheduleServerSetup.overwriteWarning(configured: false, address: "https://voice-monkey-scheduler.example.workers.dev", hasSecret: false),
            "A schedule server is already set up. Creating a new one will overwrite it."
        )
        XCTAssertEqual(
            ScheduleServerSetup.overwriteWarning(configured: false, address: "", hasSecret: true),
            "A schedule server is already set up. Creating a new one will overwrite it."
        )
        XCTAssertNil(
            ScheduleServerSetup.overwriteWarning(configured: false, address: "", hasSecret: false)
        )
    }
}
