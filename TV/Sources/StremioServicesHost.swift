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

    @Published var installed: [InstalledAddon] = []
    @Published private(set) var addonsLoading = false
    @Published private(set) var addonsError: String?

    init(
        auth: any StremioAuthService = LiveStremioAuthService(),
        http: StremioHTTPClient = StremioHTTPClient()
    ) {
        self.auth = auth
        self.http = http
        self.addons = LiveAddonRepository(client: http)
        self.catalogs = LiveCatalogService()
        self.metas = LiveMetaService()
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
