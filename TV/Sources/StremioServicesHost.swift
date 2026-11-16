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
    private(set) var library: LiveLibrarySyncService!
    private(set) var tmdb: LiveTMDBService!

    @Published var installed: [InstalledAddon] = []
    @Published private(set) var addonsLoading = false
    @Published private(set) var addonsError: String?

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
        self.tmdb = LiveTMDBService(tokenProvider: { TMDBKeychain.token })
    }

    func refreshAddons(authKey: String) async {
        addonsLoading = true
        addonsError = nil
        defer { addonsLoading = false }
        do {
            installed = try await addons.refreshAddons(authKey: authKey)
            AppLog.info("addons", "loaded \(installed.count) addon(s)")
        } catch {
            installed = addons.cachedAddons()
            addonsError = error.localizedDescription
            AppLog.warn("addons", error.localizedDescription)
        }
    }
}
