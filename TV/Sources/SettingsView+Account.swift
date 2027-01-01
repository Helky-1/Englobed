import StremioKit
import SwiftUI
import TwitchKit

extension SettingsView {
    @ViewBuilder var accountSettings: some View {
        section(nil, note: nil) {
            fact(L("Account"), "Stremio")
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
            fact(L("TMDB"), tmdbConfigured ? L("Configured") : L("Not configured"))
            row(L("Configure TMDB (QR)"), value: "") { presentation = .pairingTMDB }
            if TMDBAuth.hasKeychainToken {
                ListRow(title: L("Clear TMDB token")) {
                    TMDBKeychain.token = nil
                    services.tmdb.clearCache()
                    tmdbConfigured = TMDBAuth.isConfigured
                }
            }
            if let tmdbError = services.tmdb.lastError, !tmdbError.isEmpty {
                note(tmdbError)
            }
            note(L("Display metadata in French only. Stremio ids remain the reference for playback and sync."))
            fact(L("Twitch"), twitchLinked ? (twitchName ?? L("Linked")) : L("Not linked"))
            row(L("Connect Twitch (QR)"), value: "") { presentation = .pairingTwitch }
            if twitchLinked {
                ListRow(title: L("Disconnect Twitch")) {
                    try? TwitchTokenManager.shared.clear()
                    twitchLinked = false
                    twitchName = nil
                }
            }
            note(L("Device code login for Following, Trending, Categories, and live playback from the Twitch page."))
            ListRow(title: L("Sign out")) { session.signOut() }
        }
    }
}
