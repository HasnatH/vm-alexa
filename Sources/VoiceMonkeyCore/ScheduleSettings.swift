import Foundation

public struct ScheduleSettings: @unchecked Sendable {
    public static let addressKey = "scheduleServerAddress"
    public static let defaultAddress = ""

    private let defaults: UserDefaults
    private let secrets: any TokenStoring

    public init(
        defaults: UserDefaults = .standard,
        secrets: any TokenStoring = KeychainTokenStore(account: KeychainTokenStore.scheduleSecretAccount)
    ) {
        self.defaults = defaults
        self.secrets = secrets
    }

    public func address() -> String {
        let saved = defaults.string(forKey: Self.addressKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved
    }

    public func secret() -> String {
        secrets.load()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    public func isConfigured() -> Bool {
        !address().isEmpty && !secret().isEmpty && URL(string: address()) != nil
    }

    public func save(address: String, secret: String) throws {
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard URL(string: trimmedAddress) != nil, !trimmedAddress.isEmpty else {
            throw UserFacingError(message: "Enter the schedule server address")
        }
        if trimmedSecret.isEmpty {
            guard !self.secret().isEmpty else {
                throw UserFacingError(message: "Enter the schedule server secret")
            }
            defaults.set(trimmedAddress, forKey: Self.addressKey)
            return
        }
        defaults.set(trimmedAddress, forKey: Self.addressKey)
        try secrets.save(trimmedSecret)
    }

    public func reset() throws {
        defaults.removeObject(forKey: Self.addressKey)
        try secrets.delete()
    }
}
