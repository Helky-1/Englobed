import SwiftUI
import YouTubeMusicKit

extension SettingsView {
    @ViewBuilder var youtubeMusicSettings: some View {
        section(L("Navigation"), note: nil) {
            row(L("Legacy Music header"), value: prefs.youtubeMusicLegacyHeader ? L("On") : L("Off")) {
                prefs.youtubeMusicLegacyHeader.toggle()
            }
            note(L("Restores the previous Music header with separate title, section and action rows."))
        }
        section(L("Playback"), note: L("Kept on this Apple TV.")) {
            row(L("Legacy Now Playing"), value: prefs.youtubeMusicLegacyNowPlaying ? L("On") : L("Off")) {
                prefs.youtubeMusicLegacyNowPlaying.toggle()
            }
            note(L("Restores the previous Now Playing controls with separate setting buttons."))
            row(L("Automatic queue playback"), value: prefs.youtubeMusicAutoplayNext ? L("On") : L("Off")) {
                prefs.youtubeMusicAutoplayNext.toggle()
            }
            note(L("Automatically plays the next title in the queue at the end of the track."))
            row(L("Repeat"), value: musicRepeatModeLabel(prefs.youtubeMusicRepeat)) {
                chooser = Chooser(
                    title: L("Repeat"),
                    options: YouTubeMusicRepeatMode.allCases.map {
                        (musicRepeatModeLabel($0), $0.rawValue)
                    },
                    current: prefs.youtubeMusicRepeat.rawValue
                ) { value in
                    guard let mode = YouTubeMusicRepeatMode(rawValue: value) else { return }
                    prefs.youtubeMusicRepeat = mode
                }
            }
            row(L("Playback speed"), value: musicPlaybackRateLabel(prefs.youtubeMusicPlaybackRate)) {
                chooser = Chooser(
                    title: L("Playback speed"),
                    options: YouTubeLocalSettings.supportedMusicPlaybackRates.map {
                        (musicPlaybackRateLabel($0), String($0))
                    },
                    current: String(prefs.youtubeMusicPlaybackRate)
                ) { value in
                    guard let rate = Double(value) else { return }
                    prefs.youtubeMusicPlaybackRate = rate
                }
            }
            row(L("Preferred quality"), value: musicQualityLabel(prefs.youtubeMusicPreferredQuality)) {
                chooser = Chooser(
                    title: L("Preferred quality"),
                    options: [(L("Auto"), "0")] + YouTubeLocalSettings.supportedQualityItags.map {
                        (musicQualityLabel($0), String($0))
                    },
                    current: prefs.youtubeMusicPreferredQuality.map(String.init) ?? "0"
                ) { value in
                    prefs.youtubeMusicPreferredQuality = Int(value).flatMap { $0 > 0 ? $0 : nil }
                }
            }
            row(L("Background audio"), value: prefs.youtubeMusicBackgroundAudio ? L("On") : L("Off")) {
                prefs.youtubeMusicBackgroundAudio.toggle()
            }
            note(L("Continues audio playback when the app goes into the background or the screen turns off."))
            row(L("Prefetch next track"), value: prefs.youtubeMusicPrefetchNext ? L("On") : L("Off")) {
                prefs.youtubeMusicPrefetchNext.toggle()
            }
            note(L("Resolves one next track in memory. Signed URLs are never saved."))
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
            row(L("Clear statistics data"), value: "") {
                presentation = .musicStatisticsClear
            }
            note(L("Removes Music listening history and favorites used by statistics and mixes. YouTube history, queues and playlists are kept."))
        }
    }
}
