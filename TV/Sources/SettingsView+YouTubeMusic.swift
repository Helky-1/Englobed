import SwiftUI

extension SettingsView {
    @ViewBuilder var youtubeMusicSettings: some View {
        section(L("Playback"), note: L("Kept on this Apple TV.")) {
            row(L("Automatic queue playback"), value: prefs.youtubeMusicAutoplayNext ? L("On") : L("Off")) {
                prefs.youtubeMusicAutoplayNext.toggle()
            }
            note(L("Automatically plays the next title in the queue at the end of the track."))
            row(L("Background audio"), value: prefs.youtubeMusicBackgroundAudio ? L("On") : L("Off")) {
                prefs.youtubeMusicBackgroundAudio.toggle()
            }
            note(L("Continues audio playback when the app goes into the background or the screen turns off."))
        }
        section(L("Lyrics"), note: nil) {
            row(L("Synchronized lyrics"), value: prefs.youtubeMusicLyrics ? L("On") : L("Off")) {
                prefs.youtubeMusicLyrics.toggle()
            }
            note(L("Shows LrcLib lyrics in a player side panel and highlights the current line."))
        }
        section(L("History"), note: L("Stored locally on this Apple TV.")) {
            row(L("History size"), value: L("%ld titles", prefs.youtubeMusicMaxHistory)) {
                chooser = Chooser(
                    title: L("Maximum history"),
                    options: [25, 50, 75, 100].map { (L("%ld titles", $0), String($0)) },
                    current: String(prefs.youtubeMusicMaxHistory)
                ) { prefs.youtubeMusicMaxHistory = Int($0) ?? 50 }
            }
            note(L("Maximum number of titles kept in the playback queue history."))
            row(L("Clear favorites"), value: "") {
                MusicFavoritesStore.shared.removeAll()
            }
            note(L("Removes all titles added to YouTube Music favorites."))
        }
    }
}
