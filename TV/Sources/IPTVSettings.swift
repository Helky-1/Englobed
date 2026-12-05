import IPTVKit
import SwiftUI
import UIKit

/// Stockage multi-providers (Keychain) + migration de l’ancien credentials unique.
enum IPTVProviderStore {
    static let providersKey = "iptv.providers.v1"
    static let legacyCredentialsKey = "iptv.credentials"

    static var providers: [IPTVProvider] {
        get {
            migrateIfNeeded()
            guard let raw = Keychain.read(providersKey), let data = raw.data(using: .utf8),
                  let list = try? JSONDecoder().decode([IPTVProvider].self, from: data) else {
                return []
            }
            return list.sorted { $0.sortOrder < $1.sortOrder }
        }
        set {
            var ordered = newValue
            for index in ordered.indices {
                ordered[index].sortOrder = index
            }
            if let data = try? JSONEncoder().encode(ordered),
               let raw = String(data: data, encoding: .utf8) {
                Keychain.write(providersKey, raw)
            } else {
                Keychain.delete(providersKey)
            }
        }
    }

    static var enabledProviders: [IPTVProvider] {
        providers.filter(\.isReady)
    }

    static var isConfigured: Bool { !enabledProviders.isEmpty }

    static func provider(id: String) -> IPTVProvider? {
        providers.first { $0.id == id }
    }

    static func upsert(_ provider: IPTVProvider) {
        var list = providers
        if let index = list.firstIndex(where: { $0.id == provider.id }) {
            list[index] = provider
        } else {
            var next = provider
            next.sortOrder = list.count
            list.append(next)
        }
        providers = list
    }

    static func remove(id: String) {
        providers = providers.filter { $0.id != id }
    }

    static func setEnabled(id: String, enabled: Bool) {
        var list = providers
        guard let index = list.firstIndex(where: { $0.id == id }) else { return }
        list[index].isEnabled = enabled
        providers = list
    }

    static func move(id: String, by delta: Int) {
        var list = providers
        guard let index = list.firstIndex(where: { $0.id == id }) else { return }
        let target = index + delta
        guard list.indices.contains(target) else { return }
        list.swapAt(index, target)
        providers = list
    }

    /// Une fois : `iptv.credentials` → un `IPTVProvider`, puis suppression de la clé legacy.
    static func migrateIfNeeded() {
        let flagKey = "iptv.providers.migrated.v1"
        if UserDefaults.standard.bool(forKey: flagKey) { return }
        defer { UserDefaults.standard.set(true, forKey: flagKey) }

        if let raw = Keychain.read(providersKey), raw.data(using: .utf8) != nil,
           let data = raw.data(using: .utf8),
           let existing = try? JSONDecoder().decode([IPTVProvider].self, from: data),
           !existing.isEmpty {
            Keychain.delete(legacyCredentialsKey)
            return
        }

        guard let legacyRaw = Keychain.read(legacyCredentialsKey),
              let data = legacyRaw.data(using: .utf8),
              let creds = try? JSONDecoder().decode(IPTVCredentials.self, from: data),
              creds.isComplete else {
            return
        }

        let migrated = IPTVProvider(
            name: creds.suggestedDisplayName,
            credentials: creds,
            isEnabled: true,
            sortOrder: 0,
            createdAt: Date()
        )
        if let encoded = try? JSONEncoder().encode([migrated]),
           let raw = String(data: encoded, encoding: .utf8) {
            Keychain.write(providersKey, raw)
        }
        Keychain.delete(legacyCredentialsKey)
    }
}

/// Préférence globale `iptv.streamFormat` (défaut `.auto`) et format retenu `iptv.streamFormat.<providerId>`.
enum IPTVStreamFormatPreference {
    static var current: IPTVStreamFormat {
        get { IPTVStreamFormatStore.preference() }
        set { IPTVStreamFormatStore.setPreference(newValue) }
    }

    static func remembered(providerId: String) -> IPTVStreamFormat? {
        IPTVStreamFormatStore.remembered(providerId: providerId)
    }

    static func remember(_ format: IPTVStreamFormat, providerId: String) {
        IPTVStreamFormatStore.remember(format, providerId: providerId)
    }
}

/// Compat call sites existants (`isConfigured` / legacy).
enum IPTVKeychain {
    static var isConfigured: Bool { IPTVProviderStore.isConfigured }

    /// Lecture legacy uniquement (migration / diagnostics).
    static var credentials: IPTVCredentials? {
        get {
            IPTVProviderStore.enabledProviders.first?.credentials
        }
        set {
            if let newValue, newValue.isComplete {
                if var existing = IPTVProviderStore.providers.first {
                    existing.credentials = newValue
                    if existing.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        existing.name = newValue.suggestedDisplayName
                    }
                    IPTVProviderStore.upsert(existing)
                } else {
                    IPTVProviderStore.upsert(
                        IPTVProvider(name: newValue.suggestedDisplayName, credentials: newValue)
                    )
                }
            } else if newValue == nil {
                IPTVProviderStore.providers = []
            }
        }
    }
}

struct IPTVPairingPanel: View {
    /// `nil` = ajout ; sinon édition du provider existant.
    var editingProviderId: String? = nil
    var onSaved: () -> Void = {}

    @StateObject private var server = LocalPairingServer()
    @State private var qr: UIImage?

    var body: some View {
        VStack(spacing: Theme.px(20)) {
            Text(editingProviderId == nil ? L("Ajouter un fournisseur IPTV") : L("Modifier le fournisseur IPTV"))
                .font(Theme.font(Theme.xl, .semibold))
            Text(L("Scannez ce QR (même Wi‑Fi), choisissez Xtream ou M3U, saisissez les identifiants. Ils restent dans le trousseau de l’Apple TV."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Theme.px(560))
            if let qr {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Theme.px(240), height: Theme.px(240))
                    .padding(Theme.px(12))
                    .background(RoundedRectangle(cornerRadius: Theme.px(12)).fill(.white))
            } else {
                ProgressView()
            }
            if let url = server.pairURL {
                Text(url.absoluteString)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
            }
            if let err = server.lastError {
                ErrorText(text: err)
            }
        }
        .padding(Theme.px(24))
        .onAppear {
            server.start(kind: .iptv) { payload in
                if let data = payload.data(using: .utf8),
                   let creds = try? JSONDecoder().decode(IPTVCredentials.self, from: data),
                   creds.isComplete {
                    save(credentials: creds)
                    onSaved()
                }
            }
            refreshQR()
        }
        .onChange(of: server.pairURL?.absoluteString) { _, _ in refreshQR() }
        .onDisappear { server.stop() }
    }

    private func save(credentials: IPTVCredentials) {
        if let editingProviderId, var existing = IPTVProviderStore.provider(id: editingProviderId) {
            existing.credentials = credentials
            if existing.name == "Xtream" || existing.name == "M3U"
                || existing.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                existing.name = credentials.suggestedDisplayName
            }
            IPTVProviderStore.upsert(existing)
            return
        }
        IPTVProviderStore.upsert(
            IPTVProvider(
                name: credentials.suggestedDisplayName,
                credentials: credentials,
                isEnabled: true,
                sortOrder: IPTVProviderStore.providers.count
            )
        )
    }

    private func refreshQR() {
        guard let link = server.pairURL?.absoluteString else { return }
        qr = QRCodeImage.make(from: link)
    }
}
