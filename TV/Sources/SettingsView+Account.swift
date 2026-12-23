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
            note(L("Disable or reorder addons on this Apple TV. Delete removes an addon from your Stremio account. Refresh reloads the list; local order and off switches stay here."))
            ForEach(Array(services.managedAddons.enumerated()), id: \.element.id) { index, addon in
                addonManageRow(
                    addon,
                    index: index,
                    total: services.managedAddons.count
                )
            }
            fact(L("TMDB"), tmdbConfigured ? L("Configuré") : L("Non configuré"))
            row(L("Configurer TMDB (QR)"), value: "") { presentation = .pairingTMDB }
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
            fact(L("Twitch"), twitchLinked ? (twitchName ?? L("Linked")) : L("Not linked"))
            row(L("Connect Twitch (QR)"), value: "") { presentation = .pairingTwitch }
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
