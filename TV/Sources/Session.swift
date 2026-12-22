import Foundation
import Observation
import StremioKit
import SwiftUI

/// Session Stremio : `authKey` uniquement dans le Keychain.
@Observable
@MainActor
final class Session {
    enum Stage: Equatable {
        case needsSignIn
        case guest
        case signedIn
    }

    private(set) var stage: Stage = .needsSignIn
    private(set) var userEmail: String?
    private(set) var userName: String?
    private(set) var asking = false

    @ObservationIgnored private(set) var authKey: String?
    @ObservationIgnored private(set) var auth: any StremioAuthService
    /// Injecté à part via `.environment` — Observation fine sur le host, pas via `Session`.
    @ObservationIgnored let services: StremioServicesHost

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var leftAt: Date?

    static var askWho: Bool {
        get { Preferences.bool(.accountAskWho) }
        set { Preferences.set(newValue, for: .accountAskWho) }
    }

    init() {
        let host = StremioServicesHost()
        services = host
        auth = host.auth
        if let key = Keychain.read(Keys.authKey), !key.isEmpty {
            authKey = key
            userEmail = defaults.string(forKey: Keys.email)
            userName = userEmail
            stage = .signedIn
            // Cold start Accueil : manifests disque avant le refresh réseau (TVApp.task).
            host.hydrateCachedAddons()
        } else if defaults.bool(forKey: Keys.guestMode) {
            stage = .guest
        }
    }

    /// Opens the deliberately small, Stremio-free YouTube shell.
    func continueAsGuest() {
        authKey = nil
        stage = .guest
        defaults.set(true, forKey: Keys.guestMode)
    }

    /// Returns to the existing Stremio QR sign-in screen.
    func leaveGuestMode() {
        stage = .needsSignIn
        defaults.set(false, forKey: Keys.guestMode)
    }

    func signIn(authKey: String, email: String?) {
        self.authKey = authKey
        defaults.set(false, forKey: Keys.guestMode)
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
            // Nouvel import : ne pas réutiliser un cache bibliothèque d’une session précédente.
            services.library.clear()
            await services.refreshAddons(authKey: authKey)
            _ = try? await services.library.pull(force: true)
        }
    }

    func signOut() {
        authKey = nil
        defaults.set(false, forKey: Keys.guestMode)
        userEmail = nil
        userName = nil
        services.clearAddons()
        services.metas.clearCache()
        services.catalogs.clearCache()
        services.library.clear()
        Keychain.delete(Keys.authKey)
        defaults.removeObject(forKey: Keys.email)
        defaults.removeObject(forKey: "stremio.userId")
        stage = .needsSignIn
        AppLog.info("session", "signed out")
    }

    /// Rafraîchit les addons au lancement et sur action manuelle.
    func refreshAddons() async {
        guard let authKey else { return }
        await services.refreshAddons(authKey: authKey)
    }

    /// Supprime un addon du compte Stremio (réglages).
    func removeAddon(id: String) async {
        guard let authKey else { return }
        await services.removeAddon(id: id, authKey: authKey)
    }

    func carryOn() { asking = false }

    func left() { leftAt = Date() }

    func returned() {
        defer { leftAt = nil }
        guard stage == .signedIn, Self.askWho, let leftAt, Date().timeIntervalSince(leftAt) >= 1800 else { return }
        asking = true
    }

    func expired() {
        AppLog.warn("session", "Stremio session no longer valid")
        signOut()
    }

    private enum Keys {
        static let authKey = "stremio.authKey"
        static let email = "stremio.email"
        static let guestMode = "englobed.guestMode"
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
