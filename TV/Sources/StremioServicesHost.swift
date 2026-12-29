import Foundation
import Observation
import StremioKit
import SwiftUI

/// Conteneur des services Stremio branchés sur la session.
@Observable
@MainActor
final class StremioServicesHost {
    @ObservationIgnored let auth: any StremioAuthService
    @ObservationIgnored let addons: LiveAddonRepository
    @ObservationIgnored let http: StremioHTTPClient
    @ObservationIgnored let catalogs: LiveCatalogService
    @ObservationIgnored let metas: LiveMetaService
    @ObservationIgnored let streams: LiveStreamService
    @ObservationIgnored let subtitles: LiveSubtitleService
    @ObservationIgnored private(set) var library: LiveLibrarySyncService
    @ObservationIgnored private(set) var tmdb: LiveTMDBService

    /// Collection Stremio brute (compte), avant filtre / ordre local.
    private(set) var allAddons: [InstalledAddon] = []
    /// Addons actifs dans l’ordre local — catalogues, streams, sous-titres.
    private(set) var installed: [InstalledAddon] = []
    /// Liste Réglages (ordre local, y compris désactivés) — stockée pour Observation.
    private(set) var managedAddons: [InstalledAddon] = []
    private(set) var addonsLoading = false
    private(set) var addonsError: String?

    /// Une seule refresh in-flight (TVApp ∥ Home / Settings partagent la même Task).
    @ObservationIgnored private var inFlightRefresh: Task<Void, Never>?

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
        let library = LiveLibrarySyncService(
            client: http,
            authKeyProvider: authKeyProvider,
            diagnosticLog: { message in AppLog.warn("Library", message) }
        )
        self.library = library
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
        managedAddons = []
        addonsError = nil
    }

    func setAddonEnabled(id: String, enabled: Bool) {
        AddonLocalPrefs.setEnabled(id, enabled: enabled)
        reapplyLocalLayout()
    }

    func moveAddon(id: String, by delta: Int) {
        AddonLocalPrefs.move(id, by: delta, among: allAddons)
        reapplyLocalLayout()
    }

    /// Supprime l’addon du compte Stremio, puis met à jour la liste locale.
    func removeAddon(id: String, authKey: String) async {
        addonsLoading = true
        addonsError = nil
        defer { addonsLoading = false }
        do {
            let fetched = try await addons.uninstallAddon(id: id, authKey: authKey)
            adopt(fetched)
            AppLog.info("addons", "removed addon \(id); \(installed.count) active left")
        } catch {
            addonsError = error.localizedDescription
            AppLog.warn("addons", "remove \(id): \(error.localizedDescription)")
        }
    }

    private func adopt(_ fetched: [InstalledAddon]) {
        AddonLocalPrefs.sync(with: fetched)
        allAddons = fetched
        reapplyLocalLayout()
    }

    private func reapplyLocalLayout() {
        managedAddons = AddonLocalPrefs.ordered(allAddons)
        installed = AddonLocalPrefs.active(from: allAddons)
    }
}
