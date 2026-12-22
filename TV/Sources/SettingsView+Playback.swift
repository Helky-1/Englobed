import SwiftUI

extension SettingsView {
    @ViewBuilder var playbackSettings: some View {
        section(nil, note: L("Kept on this Apple TV.")) {
            toggle(L("Auto-play the first version"), key: "autoPlayFirst", fallback: false)
            toggle(L("Find versions when a title opens"), key: "preloadVersions", fallback: false)
            note(L("Looks for versions as soon as a title's page opens, so Play and the version list don't wait. Each title you open is looked up, even if you don't play it."))
            note(prefs.autoPlayFirst
                ? L("Play starts the first version, and resuming goes back to the version you were watching. Hold select on a title and choose Choose a version to pick instead.")
                : L("Play lists the versions to choose from, but resuming goes back to the version you were watching. Hold select on a title and choose Play straight away to start the first."))
        }
        section(L("Skipping and the next episode"), note: L("Intros, recaps and credits come from IntroDB when an IMDb id is known, and from the file's chapters when present.")) {
            toggle(L("Use IntroDB"), key: "introDB", fallback: true)
            note(L("When on, the player looks up intro, recap and credits times on IntroDB for the current episode or movie."))
            // Intro : bouton proposé uniquement (jamais automatique).
            synced(L("Intros"), key: "segmentIntro", fallback: "ask",
                   options: [(L("Show a skip button"), "ask"), (L("Don't skip"), "none")])
            note(L("The skip intro button is offered during the intro; it is never skipped automatically."))
            ForEach([("Recap", L("Recaps")), ("Outro", L("Credits")), ("Preview", L("Previews")), ("Commercial", L("Ads"))], id: \.0) { entry in
                synced(entry.1, key: "segment\(entry.0)", fallback: "ask",
                       options: [(L("Show a skip button"), "ask"), (L("Skip automatically"), "skip"), (L("Don't skip"), "none")])
            }
            toggle(L("Skip by the file's chapters"), key: "chapterSkips", fallback: true)
            row(L("Play the next episode automatically"), value: prefs.autoplayNext ? L("On") : L("Off")) {
                prefs.configure(["EnableNextEpisodeAutoPlay": !prefs.autoplayNext])
            }
            synced(L("Offer the next episode"), key: "nextPrompt", fallback: "off",
                   options: [(L("Never"), "off"), (L("At the credits"), "credits"), (L("Near the end"), "end")])
            synced(L("Without credits, offer it"), key: "nextLead", fallback: "30",
                   options: [15, 30, 45, 60, 90, 120].map { (L("%ld seconds before the end", $0), String($0)) })
            synced(L("Countdown"), key: "nextCountdown", fallback: "15",
                   options: [5, 10, 15, 30].map { (L("%ld seconds", $0), String($0)) })
            toggle(L("Play the first version when none matches"), key: "nextFallbackFirst", fallback: true)
            toggle(L("Skip filler episodes"), key: "skipFillers", fallback: true)
            toggle(L("Skip recap episodes"), key: "skipRecaps", fallback: true)
            toggle(L("Wait for episodes to air"), key: "markUnaired", fallback: true)
            synced(L("Ask if you are still watching"), key: "stillWatching", fallback: "3",
                   options: [(L("Never"), "0")] + [2, 3, 4, 5, 8].map { (L("After %ld episodes", $0), String($0)) })
            note(L("Par défaut, la fin d’un épisode ferme le lecteur et rouvre la fiche de la série. L’auto-play et l’offre « suivant » restent optionnels."))
        }
        section(L("YouTube"), note: L("Kept on this Apple TV.")) {
            row([L("Up next"), L("Automatic")].joined(separator: " — "),
                value: prefs.autoplayYouTubeNext ? L("On") : L("Off")) {
                prefs.configure(["EnableYouTubeAutoPlay": !prefs.autoplayYouTubeNext])
            }
        }
        section(L("Player controls"), note: L("Kept on this Apple TV.")) {
            row(L("Skip step"), value: L("%ld seconds", prefs.seekStep)) {
                chooser = Chooser(title: L("Skip step"), options: [5, 10, 15, 30].map { (L("%ld seconds", $0), String($0)) },
                                  current: String(prefs.seekStep)) { prefs.seekStep = Int($0) ?? 10 }
            }
            row(L("Show time left"), value: prefs.showTimeLeft ? L("On") : L("Off")) { prefs.showTimeLeft.toggle() }
            row(L("Show the clock"), value: prefs.showClock ? L("On") : L("Off")) { prefs.showClock.toggle() }
            row(L("Held speed"), value: L("%@×", rateName(prefs.holdRate))) {
                chooser = Chooser(title: L("Held speed"), options: [1.5, 2, 3].map { (L("%@×", rateName($0)), String($0)) },
                                  current: String(prefs.holdRate)) { prefs.holdRate = Double($0) ?? 2 }
            }
            note(L("How fast playback runs while you hold Select on the video."))
            row(L("Seek bar previews"), value: prefs.seekPreviews ? L("On") : L("Off")) { prefs.seekPreviews.toggle() }
            row(L("Show the controls on pause and skip"), value: prefs.showOnPauseAndSkip ? L("On") : L("Off")) {
                prefs.showOnPauseAndSkip.toggle()
            }
        }
        section(L("Live TV"), note: L("Kept on this Apple TV. Each works with the Apple TV's own Match Content setting on.")) {
            row(L("Match frame rate"), value: prefs.liveMatchFrameRate ? L("On") : L("Off")) { prefs.liveMatchFrameRate.toggle() }
            row(L("Match dynamic range"), value: prefs.liveMatchDynamicRange ? L("On") : L("Off")) { prefs.liveMatchDynamicRange.toggle() }
            note(L("Off, the TV keeps the mode it's in when a channel starts, so channels start sooner, without the blank of a mode change."))
        }
        section(L("Twitch"), note: L("Kept on this Apple TV. A community proxy is tried first when available.")) {
            row(L("Ads"), value: twitchAdProtectionLabel(prefs.twitchAdProtection)) {
                chooser = Chooser(
                    title: L("Ads"),
                    options: [
                        (L("Delay (~32 s)"), "delay"),
                        (L("Mute during ads"), "mute"),
                        (L("Off"), "off"),
                    ],
                    current: prefs.twitchAdProtection
                ) { prefs.twitchAdProtection = $0 }
            }
            note(twitchAdProtectionNote(prefs.twitchAdProtection))
        }
        section(L("Video"), note: nil) {
            row(L("Anime upscaling"), value: prefs.animeUpscaling ? L("On") : L("Off")) {
                prefs.animeUpscaling.toggle()
            }
            note(L("Anime up to 1080p is upscaled for your TV with Anime4K's line-art network, for sharper lines. Applies to titles with an anime database id, and only to SDR video. Changes take effect from the next title."))
        }
    }

    private func rateName(_ rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))
    }

    private func twitchAdProtectionLabel(_ raw: String) -> String {
        switch raw {
        case "mute": return L("Mute during ads")
        case "off": return L("Off")
        default: return L("Delay (~32 s)")
        }
    }

    private func twitchAdProtectionNote(_ raw: String) -> String {
        switch raw {
        case "mute":
            return L("Live with no extra delay. Sound is muted and a banner shows while ads are detected.")
        case "off":
            return L("Usher playback with no protection — Twitch ads may play through.")
        default:
            return L("Avoids stitched ads by playing about 32 seconds behind the live edge.")
        }
    }
}
