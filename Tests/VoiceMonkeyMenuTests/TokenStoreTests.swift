import XCTest
@testable import VoiceMonkeyCore

final class TokenStoreTests: XCTestCase {
    func testKeychainSavesReplacesAndDeletesAToken() throws {
        let store = KeychainTokenStore(service: "local.voicemonkey.menu.tests.\(UUID().uuidString)")
        defer { try? store.delete() }

        XCTAssertNil(store.load())
        try store.save("alpha")
        XCTAssertEqual(store.load(), "alpha")
        try store.save("beta")
        XCTAssertEqual(store.load(), "beta")
        try store.delete()
        XCTAssertNil(store.load())
    }

    func testScheduleSecretUsesASeparateKeychainAccount() throws {
        let service = "local.voicemonkey.menu.tests.\(UUID().uuidString)"
        let tokenStore = KeychainTokenStore(service: service, account: "api-token")
        let secretStore = KeychainTokenStore(service: service, account: "schedule-secret")
        defer {
            try? tokenStore.delete()
            try? secretStore.delete()
        }

        try tokenStore.save("voice-token")
        try secretStore.save("schedule-secret-value")
        XCTAssertEqual(tokenStore.load(), "voice-token")
        XCTAssertEqual(secretStore.load(), "schedule-secret-value")
        try secretStore.delete()
        XCTAssertEqual(tokenStore.load(), "voice-token")
        XCTAssertNil(secretStore.load())
    }
}
