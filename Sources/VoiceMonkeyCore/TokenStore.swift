import Foundation
import Security

public protocol TokenStoring: Sendable {
    func load() -> String?
    func save(_ token: String) throws
    func delete() throws
}

public enum TokenStoreError: Error {
    case keychain(OSStatus)
}

final class MemoryTokenStore: TokenStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(_ token: String? = nil) {
        self.token = token
    }

    public func load() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    public func save(_ token: String) {
        lock.lock()
        defer { lock.unlock() }
        self.token = token
    }

    public func delete() {
        lock.lock()
        defer { lock.unlock() }
        token = nil
    }
}

public struct KeychainTokenStore: TokenStoring, Sendable {
    public static let defaultService = "local.vmalexa.app"
    public static let tokenAccount = "api-token"
    public static let scheduleSecretAccount = "schedule-secret"

    private var service: String
    private var account: String

    public init(
        service: String = KeychainTokenStore.defaultService,
        account: String = KeychainTokenStore.tokenAccount
    ) {
        self.service = service
        self.account = account
    }

    public func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let token, !token.isEmpty else { return nil }
        return token
    }

    public func save(_ token: String) throws {
        try delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(token.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        if let access = unrestrictedAccess() {
            query[kSecAttrAccess as String] = access
        }
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw TokenStoreError.keychain(status)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TokenStoreError.keychain(status)
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func unrestrictedAccess() -> SecAccess? {
        var access: SecAccess?
        guard SecAccessCreate("Voice Monkey" as CFString, nil, &access) == errSecSuccess, let access else {
            return nil
        }
        guard let acls = SecAccessCopyMatchingACLList(access, kSecACLAuthorizationDecrypt) as? [SecACL] else {
            return access
        }
        for acl in acls {
            SecACLSetContents(acl, nil, "Voice Monkey" as CFString, [])
        }
        return access
    }
}
