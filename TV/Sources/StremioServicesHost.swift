import Foundation
import StremioKit
import SwiftUI

/// Conteneur des services Stremio branchés sur la session.
@MainActor
final class StremioServicesHost: ObservableObject {
    let auth: any StremioAuthService
    let addons: LiveAddonRepository
    let http: StremioHTTPClient
    let catalogs: LiveCatalogService
    let metas: LiveMetaService
    let streams: LiveStreamService
    let subtitles: LiveSubtitleService
    private(set) var library: LiveLibrarySyncService
    private(set) var tmdb: LiveTMDBService

    /// Collection Stremio brute (compte), avant filtre / ordre local.
    @Published private(set) var allAddons: [InstalledAddon] = []
    /// Addons actifs dans l’ordre local — catalogues, streams, sous-titres.
    @Published private(set) var installed: [InstalledAddon] = []
    @Published private(set) var addonsLoading = false
    @Published private(set) var addonsError: String?

    /// Une seule refresh in-flight (TVApp ∥ Home / Settings partagent la même Task).
    private var inFlightRefresh: Task<Void, Never>?

    init(
        auth: any StremioAuthService = LiveStremioAuthService(),
        http: StremioHTTPClient = StremioHTTPClient(),
        authKeyProvider: @escaping @Sendable () -> String? = { Keychain.read("stremio.authKey") }
    ) {
        self.auth = auth
        self.http = http
        self.addons = LiveAddonRepository(client: http)
        self.catalogs = LiveCatalogService()
        self.metas = LiveMetaService()
        self.streams = LiveStreamService()
        self.subtitles = LiveSubtitleService()
        self.library = LiveLibrarySyncService(client: http, authKeyProvider: authKeyProvider)
        let tmdb = LiveTMDBService(tokenProvider: { TMDBAuth.resolvedToken() })
        tmdb.diagnosticLog = { message in AppLog.info("tmdb", message) }
        self.tmdb = tmdb
    }

    /// Restaure collection + manifests disque pour débloquer l’Accueil avant le réseau.
    func hydrateCachedAddons() {
        let cached = addons.hydrateCachedAddons()
        guard !cached.isEmpty else { return }
        adopt(cached)
        AppLog.info("addons", "hydrated \(allAddons.count) addon(s) from disk, \(installed.count) active")
    }

    func refreshAddons(authKey: String) async {
        if let existing = inFlightRefresh {
            await existing.value
            return
        }
        let task = Task { @MainActor in
            await self.performRefreshAddons(authKey: authKey)
        }
        inFlightRefresh = task
        await task.value
        if inFlightRefresh == task {
            inFlightRefresh = nil
        }
    }

    private func performRefreshAddons(authKey: String) async {
        addonsLoading = true
        addonsError = nil
        defer { addonsLoading = false }
        do {
            let fetched = try await addons.refreshAddons(authKey: authKey)
            adopt(fetched)
            AppLog.info("addons", "loaded \(allAddons.count) addon(s), \(installed.count) active")
        } catch {
            adopt(addons.cachedAddons())
            addonsError = error.localizedDescription
            AppLog.warn("addons", error.localizedDescription)
        }
    }

    func clearAddons() {
        allAddons = []
        installed = []
        addonsError = nil
    }

    /// Liste affichée dans Réglages (ordre local, y compris désactivés).
    var managedAddons: [InstalledAddon] {
        AddonLocalPrefs.ordered(allAddons)
    }

    func setAddonEnabled(id: String, enabled: Bool) {
        AddonLocalPrefs.setEnabled(id, enabled: enabled)
        reapplyLocalLayout()
    }

    func moveAddon(id: String, by delta: Int) {
        AddonLocalPrefs.move(id, by: delta, among: allAddons)
        reapplyLocalLayout()
    }

    private func adopt(_ fetched: [InstalledAddon]) {
        AddonLocalPrefs.sync(with: fetched)
        allAddons = fetched
        reapplyLocalLayout()
    }

    private func reapplyLocalLayout() {
        installed = AddonLocalPrefs.active(from: allAddons)
        objectWillChange.send()
    }
}
