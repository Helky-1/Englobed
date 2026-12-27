import SwiftUI
import YouTubeKit

extension SettingsView {
    @ViewBuilder var youtubeSettings: some View {
        VStack(alignment: .leading, spacing: Theme.px(28)) {
            section(L("Playback"), note: L("Kept on this Apple TV.")) {
                row(
                    L("Legacy YouTube navigation"),
                    value: prefs.youtubeLegacyNavigation ? L("On") : L("Off")
                ) {
                    prefs.youtubeLegacyNavigation.toggle()
                }
                row(
                    L("Legacy YouTube player"),
                    value: prefs.youtubeLegacyPlayer ? L("On") : L("Off")
                ) {
                    prefs.youtubeLegacyPlayer.toggle()
                }
                row(L("Automatic up next"), value: prefs.autoplayYouTubeNext ? L("On") : L("Off")) {
                    prefs.autoplayYouTubeNext.toggle()
                }
                note(L("Automatically plays the first YouTube recommendation at the end of the video."))
                row(L("Preferred quality"), value: youtubeQualityLabel) {
                    chooser = Chooser(
                        title: L("Preferred quality"),
                        options: [
                            (L("Auto"), "0"),
                            (L("1080p"), "137"),
                            (L("720p"), "136"),
                            (L("480p"), "135"),
                            (L("360p"), "134"),
                            (L("240p"), "133"),
                            (L("144p"), "160"),
                        ],
                        current: prefs.youtubePreferredQuality.map(String.init) ?? "0"
                    ) { picked in
                        prefs.youtubePreferredQuality = Int(picked).flatMap { $0 > 0 ? $0 : nil }
                    }
                }
                note(L("Default video quality for YouTube playback. Auto lets the resolver choose."))
                row(L("Live subtitles"), value: prefs.youtubeLiveCaptions ? L("On") : L("Off")) {
                    prefs.youtubeLiveCaptions.toggle()
                }
                note(L("Automatically turns on subtitles for YouTube live streams when available."))
                row(L("YouTube live DVR"), value: youtubeDVRLabel) {
                    chooser = Chooser(
                        title: L("YouTube live DVR"),
                        options: [
                            (L("Off"), "0"),
                            (L("5 min"), "300"),
                            (L("15 min"), "900"),
                        ],
                        current: prefs.youtubeDVRWindowSeconds.map { String(Int($0)) } ?? "0"
                    ) { picked in
                        prefs.youtubeDVRWindowSeconds = Int(picked).flatMap { $0 > 0 ? Double($0) : nil }
                    }
                }
                note(L("Only YouTube live streams are affected. The seekable window can be shorter when device storage is limited; off preserves the previous live-only behavior."))
            }
            section(
                L("SponsorBlock"),
                note: L("Disabled categories are never requested. Manual shows a skip button; Automatic skips it.")
            ) {
                ForEach(SponsorBlockCategory.allCases, id: \.self) { category in
                    let mode = prefs.youtubeSponsorBlockModes.mode(for: category)
                    row(
                        youTubeSponsorBlockCategoryLabel(category),
                        value: youTubeSponsorBlockModeLabel(mode)
                    ) {
                        chooser = Chooser(
                            title: youTubeSponsorBlockCategoryLabel(category),
                            options: SponsorBlockMode.allCases.map {
                                (youTubeSponsorBlockModeLabel($0), $0.rawValue)
                            },
                            current: mode.rawValue
                        ) { picked in
                            var settings = prefs.youtubeSponsorBlockModes
                            settings.set(SponsorBlockMode(rawValue: picked) ?? .off, for: category)
                            prefs.youtubeSponsorBlockModes = settings
                        }
                    }
                }
            }
            section(
                L("Content filters"),
                note: L("Hidden items remain playable from direct links.")
            ) {
                row(
                    L("Hide Shorts"),
                    value: youtubeLocalData.contentFilters.hidesShorts ? L("On") : L("Off")
                ) {
                    _ = youtubeLocalData.setHidesShorts(!youtubeLocalData.contentFilters.hidesShorts)
                }
                if youtubeLocalData.contentFilters.hiddenVideos.isEmpty,
                   youtubeLocalData.contentFilters.hiddenChannels.isEmpty {
                    note(L("No hidden videos or channels."))
                }
                ForEach(youtubeLocalData.contentFilters.hiddenVideos) { entry in
                    row(
                        entry.metadata.title ?? entry.metadata.videoID.rawValue,
                        value: L("Unhide")
                    ) {
                        _ = youtubeLocalData.unhideVideo(entry.metadata.videoID)
                    }
                }
                ForEach(youtubeLocalData.contentFilters.hiddenChannels) { channel in
                    row(channel.title, value: L("Unhide")) {
                        _ = youtubeLocalData.unhideChannel(channel.channelID)
                    }
                }
                if youtubeLocalData.lastOperationFailed {
                    note(L("Couldn't update content filters. Try again."))
                }
            }
            section(L("History"), note: L("Stored locally on this Apple TV.")) {
                row(L("Recent videos"), value: L("%ld / %ld", youtubeRecentsCount, prefs.youtubeMaxRecents)) {
                    chooser = Chooser(
                        title: L("Maximum recent videos"),
                        options: [5, 8, 10, 15, 20].map { (L("%ld videos", $0), String($0)) },
                        current: String(prefs.youtubeMaxRecents)
                    ) { prefs.youtubeMaxRecents = Int($0) ?? 8 }
                }
                note(L("Maximum number of videos kept in YouTube recents."))
                row(L("Clear recents"), value: "") {
                    YouTubeRecentsStore.clearAll()
                }
                row(L("Clear playback progress"), value: "") {
                    YouTubeProgressStore.clearAll()
                }
                note(L("Deletes the saved resume position for each YouTube video."))
            }
            section(L("Diagnostic"), note: L("Local diagnostic, without media URLs or credentials.")) {
                row(L("YouTube diagnostic"), value: "") {
                    presentation = .youtubeDiagnostic
                }
                note(L("Shows the configuration, client attempts, requested and selected qualities, and redacted errors."))
            }
        }
        .task(id: prefs.youtubeMaxRecents) {
            await youtubeLocalData.load()
            refreshYouTubeRecentsCount()
        }
        .onReceive(NotificationCenter.default.publisher(for: YouTubeRecentsStore.didChange)) { _ in
            refreshYouTubeRecentsCount()
        }
    }

    private func refreshYouTubeRecentsCount() {
        youtubeRecentsCount = YouTubeRecentsStore.loadIDs().count
    }

    private var youtubeDVRLabel: String {
        switch prefs.youtubeDVRWindowSeconds {
        case 300?: return L("5 min")
        case 900?: return L("15 min")
        default: return L("Off")
        }
    }

    private var youtubeQualityLabel: String {
        guard let itag = prefs.youtubePreferredQuality else { return L("Auto") }
        switch itag {
        case 137: return L("1080p")
        case 136: return L("720p")
        case 135: return L("480p")
        case 134: return L("360p")
        case 133: return L("240p")
        case 160: return L("144p")
        default: return L("Auto")
        }
    }
}
