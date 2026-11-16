import Foundation
import StremioKit
import SwiftUI

/// Session Stremio : `authKey` uniquement dans le Keychain.
@MainActor
final class Session: ObservableObject {
    enum Stage: Equatable {
        case needsSignIn
        case signedIn
    }

    @Published private(set) var stage: Stage = .needsSignIn
    @Published private(set) var userEmail: String?
    @Published private(set) var userName: String?
    /// Conservé pour compatibilité temporaire avec l’UI Jellyfin (retiré aux étapes suivantes).
    @Published private(set) var serverName: String? = "Stremio"
    @Published private(set) var isStock = false
    @Published private(set) var asking = false

    private(set) var authKey: String?
    private(set) var client: JellyfinClient?
    private(set) var userId: String?
    private(set) var auth: any StremioAuthService
    let services: StremioServicesHost

    private let defaults = UserDefaults.standard
    private var leftAt: Date?

    static var askWho: Bool {
        get { UserDefaults.standard.bool(forKey: "account.askWho") }
        set { UserDefaults.standard.set(newValue, forKey: "account.askWho") }
    }

    init() {
        let host = StremioServicesHost()
        services = host
        auth = host.auth
        if let key = Keychain.read(Keys.authKey), !key.isEmpty {
            authKey = key
            userEmail = defaults.string(forKey: Keys.email)
            userName = userEmail
            userId = defaults.string(forKey: Keys.userId)
            stage = .signedIn
        }
    }

    func signIn(authKey: String, email: String?) {
        self.authKey = authKey
        Keychain.write(Keys.authKey, authKey)
        if let email, !email.isEmpty {
            userEmail = email
            userName = email
            defaults.set(email, forKey: Keys.email)
        }
        stage = .signedIn
        asking = false
        AppLog.info("session", "signed in to Stremio")
        Task {
            await services.refreshAddons(authKey: authKey)
            _ = try? await services.library.pull(force: true)
        }
    }

    func signOut() {
        authKey = nil
        userEmail = nil
        userName = nil
        userId = nil
        client = nil
        services.clearAddons()
        services.metas.clearCache()
        services.catalogs.clearCache()
        Keychain.delete(Keys.authKey)
        defaults.removeObject(forKey: Keys.email)
        defaults.removeObject(forKey: Keys.userId)
        stage = .needsSignIn
        AppLog.info("session", "signed out")
    }

    /// Rafraîchit les addons au lancement et sur action manuelle.
    func refreshAddons() async {
        guard let authKey else { return }
        await services.refreshAddons(authKey: authKey)
    }

    func carryOn() { asking = false }

    func left() { leftAt = Date() }

    func returned() {
        defer { leftAt = nil }
        guard stage == .signedIn, Self.askWho, let leftAt, Date().timeIntervalSince(leftAt) >= 1800 else { return }
        asking = true
    }

    func forgetServer() { signOut() }

    func expired() {
        AppLog.warn("session", "Stremio session no longer valid")
        signOut()
    }

    func readServerKind() async {}

    private enum Keys {
        static let authKey = "stremio.authKey"
        static let email = "stremio.email"
        static let userId = "stremio.userId"
    }
}

/// Generic password items for this app alone.
enum Keychain {
    private static let service = "com.englobed.tv"

    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }

    static func read(_ key: String) -> String? {
        var query = query(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ key: String, _ value: String) {
        delete(key)
        var item = query(key)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete(_ key: String) {
        SecItemDelete(query(key) as CFDictionary)
    }
}
