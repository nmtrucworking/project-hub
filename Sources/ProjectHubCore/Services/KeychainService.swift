import Foundation
import Security

public struct OAuthTokenBundle: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public var scope: String?
    public var accountEmail: String?
    public var accountName: String?

    public init(
        accessToken: String,
        refreshToken: String? = nil,
        expiresAt: Date,
        scope: String? = nil,
        accountEmail: String? = nil,
        accountName: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.scope = scope
        self.accountEmail = accountEmail
        self.accountName = accountName
    }

    public var isExpired: Bool {
        Date().addingTimeInterval(90) >= expiresAt
    }
}

public protocol TokenStore: Sendable {
    func save(_ token: OAuthTokenBundle, for account: String) throws
    func load(for account: String) throws -> OAuthTokenBundle?
    func delete(for account: String) throws
}

public enum KeychainError: LocalizedError, Sendable {
    case unexpectedStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return "Lỗi macOS Keychain (mã \(status))"
        }
    }
}

public final class KeychainTokenStore: TokenStore, Sendable {
    private let service: String

    public init(service: String = "com.projecthub.macos.oauth") {
        self.service = service
    }

    public func save(_ token: OAuthTokenBundle, for account: String) throws {
        let data = try JSONEncoder().encode(token)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func load(for account: String) throws -> OAuthTokenBundle? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.unexpectedStatus(status)
        }
        return try JSONDecoder().decode(OAuthTokenBundle.self, from: data)
    }

    public func delete(for account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

public final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: OAuthTokenBundle] = [:]

    public init() {}

    public func save(_ token: OAuthTokenBundle, for account: String) throws {
        lock.lock(); defer { lock.unlock() }
        storage[account] = token
    }

    public func load(for account: String) throws -> OAuthTokenBundle? {
        lock.lock(); defer { lock.unlock() }
        return storage[account]
    }

    public func delete(for account: String) throws {
        lock.lock(); defer { lock.unlock() }
        storage.removeValue(forKey: account)
    }
}
