import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

extension SettingsView {
    @ViewBuilder var accountSettings: some View {
        section(nil, note: nil) {
            fact(L("Compte"), "Stremio")
            fact(L("Signed in as"), session.userEmail ?? session.userName ?? "")
            fact(L("Addons"), "\(services.installed.count)/\(services.allAddons.count)")
            row(L("Refresh addons"), value: services.addonsLoading ? L("…") : "") {
                Task { await session.refreshAddons() }
            }
            if let err = services.addonsError {
                note(err)
            }
            note(L("Disable or reorder addons on this Apple TV. Refresh reloads the list from your Stremio account; local order and off switches stay here."))
            ForEach(Array(services.managedAddons.enumerated()), id: \.element.id) { index, addon in
                addonManageRow(addon, index: index, total: services.managedAddons.count)
            }
            fact(L("TMDB"), tmdbConfigured ? L("Configuré") : L("Non configuré"))
            row(L("Configurer TMDB (QR)"), value: "") { pairingTMDB = true }
            if TMDBAuth.hasKeychainToken {
                Button(L("Effacer le jeton TMDB")) {
                    TMDBKeychain.token = nil
                    services.tmdb.clearCache()
                    tmdbConfigured = TMDBAuth.isConfigured
                }
                .buttonStyle(SoftPillStyle())
            }
            if let tmdbError = services.tmdb.lastError, !tmdbError.isEmpty {
                note(tmdbError)
            }
            note(L("Métadonnées d’affichage en français uniquement. Les ids Stremio restent la référence pour lecture et sync."))
            fact(
                L("IPTV"),
                iptvProviders.isEmpty
                    ? L("Non configuré")
                    : L("%ld fournisseur(s)", iptvProviders.count)
            )
            row(L("Ajouter un fournisseur IPTV (QR)"), value: "") {
                editingIPTVProviderId = nil
                pairingIPTV = true
            }
            ForEach(Array(iptvProviders.enumerated()), id: \.element.id) { index, provider in
                iptvProviderRow(provider, index: index, total: iptvProviders.count)
            }
            if !iptvProviders.isEmpty {
                Button(L("Tout effacer (IPTV)")) {
                    IPTVProviderStore.providers = []
                    iptvProviders = []
                    IPTVStore.shared.providersChanged()
                }
                .buttonStyle(SoftPillStyle())
            }
            note(L("Plusieurs fournisseurs Xtream / M3U : chaînes et lecture live depuis Live TV. Un échec n’empêche pas les autres."))
            iptvStreamFormatRow()
            iptvUserAgentRow()
            fact(L("Twitch"), twitchLinked ? (twitchName ?? L("Linked")) : L("Not linked"))
            row(L("Connect Twitch (QR)"), value: "") { pairingTwitch = true }
            if twitchLinked {
                Button(L("Disconnect Twitch")) {
                    try? TwitchTokenManager.shared.clear()
                    twitchLinked = false
                    twitchName = nil
                }
                .buttonStyle(SoftPillStyle())
            }
            note(L("Device code login for Following, Trending, Categories, and live playback from the Twitch page."))
            Button(L("Se déconnecter")) { session.signOut() }
                .buttonStyle(SoftPillStyle())
                .padding(.top, Theme.px(4))
        }
    }
}
