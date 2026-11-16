import Foundation
#if canImport(Security)
import Security
#endif

public protocol TwitchTokenStoring: Sendable {
    func load() -> TwitchTokens?
    func save(_ tokens: TwitchTokens) throws
    func clear() throws
}

#if canImport(Security)
public final class KeychainTwitchTokenStore: TwitchTokenStoring, @unchecked Sendable {
    private let service: String
    private let account: String

    public init(
        service: String = "com.englobed.tv.twitch",
        account: String = "oauth"
    ) {
        self.service = service
        self.account = account
    }

    public func load() -> TwitchTokens? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(TwitchTokens.self, from: data)
    }

    public func save(_ tokens: TwitchTokens) throws {
        let data = try JSONEncoder().encode(tokens)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw TwitchError.message("Keychain save failed (\(addStatus))")
            }
        } else if status != errSecSuccess {
            throw TwitchError.message("Keychain update failed (\(status))")
        }
    }

    public func clear() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TwitchError.message("Keychain clear failed (\(status))")
        }
    }
}
#endif

public final class UserDefaultsTwitchTokenStore: TwitchTokenStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard, key: String = "com.englobed.twitch.oauth") {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> TwitchTokens? {
        lock.lock(); defer { lock.unlock() }
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(TwitchTokens.self, from: data)
    }

    public func save(_ tokens: TwitchTokens) throws {
        lock.lock(); defer { lock.unlock() }
        defaults.set(try JSONEncoder().encode(tokens), forKey: key)
    }

    public func clear() throws {
        lock.lock(); defer { lock.unlock() }
        defaults.removeObject(forKey: key)
    }
}
