import Foundation

public enum IdentityMigration {
    public static let oldService = "local.voicemonkey.menu"
    public static let newService = "local.vmalexa.app"
    public static let defaultsKeys = [
        "routinePreferences",
        "lastTriggered",
        "lastTriggeredScheduled",
        "manualHistory",
        "scheduleServerAddress",
    ]

    public static func run(
        oldDefaults: UserDefaults? = UserDefaults(suiteName: oldService),
        newDefaults: UserDefaults = .standard
    ) {
        if let oldDefaults {
            copyDefaults(from: oldDefaults, to: newDefaults)
        }
        copySecrets(from: oldService, to: newService)
    }

    public static func copyDefaults(from old: UserDefaults, to new: UserDefaults) {
        for key in defaultsKeys {
            if new.object(forKey: key) == nil, let value = old.object(forKey: key) {
                new.set(value, forKey: key)
            }
        }
    }

    public static func copySecrets(from oldService: String, to newService: String) {
        for account in [KeychainTokenStore.tokenAccount, KeychainTokenStore.scheduleSecretAccount] {
            let destination = KeychainTokenStore(service: newService, account: account)
            if destination.load() != nil { continue }
            let source = KeychainTokenStore(service: oldService, account: account)
            if let value = source.load() {
                try? destination.save(value)
            }
        }
    }
}
