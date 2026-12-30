import XCTest
@testable import VoiceMonkeyCore

final class IdentityMigrationTests: XCTestCase {
    func testCopiesDefaultsOnlyWhenTheNewKeyIsMissing() {
        let old = UserDefaults(suiteName: "local.voicemonkey.menu.tests.\(UUID().uuidString)")!
        let new = UserDefaults(suiteName: "local.vmalexa.app.tests.\(UUID().uuidString)")!
        old.set("https://example.test", forKey: "scheduleServerAddress")
        old.set(["plug": 1], forKey: "lastTriggered")
        IdentityMigration.copyDefaults(from: old, to: new)
        XCTAssertEqual(new.string(forKey: "scheduleServerAddress"), "https://example.test")
        XCTAssertEqual((new.dictionary(forKey: "lastTriggered")?["plug"] as? NSNumber)?.intValue, 1)
        new.set("https://kept.test", forKey: "scheduleServerAddress")
        IdentityMigration.copyDefaults(from: old, to: new)
        XCTAssertEqual(new.string(forKey: "scheduleServerAddress"), "https://kept.test")
    }

    func testCopiesSecretsOnlyWhenTheNewServiceIsEmpty() throws {
        let oldService = "local.voicemonkey.menu.tests.\(UUID().uuidString)"
        let newService = "local.vmalexa.app.tests.\(UUID().uuidString)"
        let oldToken = KeychainTokenStore(service: oldService, account: "api-token")
        let oldSecret = KeychainTokenStore(service: oldService, account: "schedule-secret")
        let newToken = KeychainTokenStore(service: newService, account: "api-token")
        let newSecret = KeychainTokenStore(service: newService, account: "schedule-secret")
        defer {
            try? oldToken.delete()
            try? oldSecret.delete()
            try? newToken.delete()
            try? newSecret.delete()
        }
        try oldToken.save("voice-token")
        try oldSecret.save("schedule-secret-value")
        IdentityMigration.copySecrets(from: oldService, to: newService)
        XCTAssertEqual(newToken.load(), "voice-token")
        XCTAssertEqual(newSecret.load(), "schedule-secret-value")
        try newToken.save("kept-token")
        IdentityMigration.copySecrets(from: oldService, to: newService)
        XCTAssertEqual(newToken.load(), "kept-token")
    }
}
