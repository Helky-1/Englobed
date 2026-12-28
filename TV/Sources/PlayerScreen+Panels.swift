import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

struct PlayerPanelView: View {
    @Environment(Session.self) private var session
    @Bindable var model: PlayerModel
    let panel: PlayerPanel
    let play: (Item) -> Void
    let done: () -> Void
    @State private var episodes: [Item] = []
    @Environment(Preferences.self) private var prefs
    @State private var allLanguages = false

    var listedSubtitles: [TrackInfo] {
        guard prefs.listOnlyMyLanguages == true, !allLanguages else { return model.subtitleTracks }
        let mine = model.tracks.subtitleLanguages
        return model.subtitleTracks.filter { track in
            track.id == model.activeSubtitle || LanguageCodes.normal(track.language) == nil
                || mine.contains { LanguageCodes.same($0, track.language) }
        }
    }

    var body: some View {
        OptionsPanel(title: panelTitle, onDismiss: done) {
            Group {
                if panel == .lyrics {
                    LyricsPanelView(
                        model: model,
                        verticalPadding: EnglobedTheme.Design.space64
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                            switch panel {
                            case .tracks:
                                if model.isYouTubeAdvancedPlayback {
                                    row(model.youTubeAutomaticTrackLabel, on: !model.youTubePreferences.hasExplicitSubtitlePreference) {
                                        model.clearYouTubeSubtitlePreference()
                                    }
                                }
                                row(
                                    L("Off"),
                                    on: model.isYouTubeAdvancedPlayback
                                        ? model.youTubePreferences.hasExplicitSubtitlePreference
                                            && !model.youTubePreferences.subtitlesEnabled
                                        : model.activeSubtitle == nil
                                ) { model.selectSubtitle(nil) }
                                ForEach(listedSubtitles) { track in
                                    row(label(track), on: track.id == model.activeSubtitle) {
                                        model.selectSubtitle(track.id)
                                    }
                                }
                                if listedSubtitles.count < model.subtitleTracks.count {
                                    row(L("More languages"), on: false) { allLanguages = true }
                                }
                                if let fallback = model.youTubeSubtitleTrackFallbackMessage {
                                    panelMessage(fallback)
                                }
                            case .audio:
                                if model.isYouTubeAdvancedPlayback, !model.canSelectYouTubeAudioTracks {
                                    panelMessage(model.youTubeAudioSelectionUnavailableMessage)
                                } else {
                                    if model.isYouTubeAdvancedPlayback {
                                        row(model.youTubeAutomaticTrackLabel, on: model.youTubePreferences.audioTrack == nil) {
                                            model.clearYouTubeAudioPreference()
                                        }
                                    }
                                    if model.audioTracks.isEmpty {
                                        panelMessage(L("This version has one audio track."))
                                    }
                                    ForEach(model.audioTracks) { track in
                                        row(label(track), detail: audioDetail(track), on: track.id == model.activeAudio) {
                                            model.selectAudio(track.id)
                                        }
                                    }
                                    if let fallback = model.youTubeAudioTrackFallbackMessage {
                                        panelMessage(fallback)
                                    }
                                }
                            case .chapters:
                                ForEach(model.chapters, id: \.id) { chapter in
                                    ChapterRow(model: model, chapter: chapter, time: clock(chapter.start)) {
                                        model.seek(to: chapter.start)
                                        done()
                                    }
                                }
                            case .sync:
                                group(L("Subtitles")) {
                                    stepper(model.subtitleDelay, step: 0.1) { model.setSubtitleDelay($0) }
                                }
                                group(L("Audio")) {
                                    stepper(model.audioDelay, step: 0.05) { model.setAudioDelay($0) }
                                }
                                panelMessage(L("Later shows subtitles, or plays the sound, after the picture; earlier, before it. Kept for this title."))
                            case .episodes:
                                if episodes.isEmpty { ProgressView().frame(maxWidth: .infinity) }
                                ForEach(episodes) { episode in
                                    row(
                                        episode.displayTitle,
                                        detail: episode.userData?.played == true ? L("Watched") : episode.timeLeft,
                                        on: episode.id == model.request.item.id
                                    ) {
                                        if episode.id != model.request.item.id { play(episode) }
                                    }
                                }
                            case .quality:
                                if model.request.isYouTubePlayback {
                                    youtubeQualityGroup
                                } else {
                                    ForEach(model.twitchQualities) { quality in
                                        row(
                                            twitchQualityLabel(quality),
                                            detail: twitchQualityDetail(quality),
                                            on: quality.id == model.selectedTwitchQualityID
                                        ) {
                                            model.selectTwitchQuality(quality)
                                            done()
                                        }
                                    }
                                }
                            case .lyrics:
                                EmptyView()
                            case .speed:
                                ForEach(model.youTubePlaybackRates, id: \.self) { rate in
                                    row(youTubePlaybackRateLabel(rate), on: model.speed == rate) {
                                        chooseYouTubePlaybackRate(rate)
                                    }
                                }
                            case .youTubeInfo:
                                YouTubePlayerInfoPanel(model: model, play: play)
                            case .anime:
                                animePanel
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
            }
        }
        .task(id: panel) { if panel == .episodes { await loadEpisodes() } }
    }

    private var panelTitle: String {
        switch panel {
        case .tracks, .sync: return L("Subtitles")
        case .audio: return L("Audio")
        case .chapters: return L("Chapters")
        case .episodes:
            return model.request.item.parentIndexNumber.map { L("Season %@", "\($0)") } ?? L("Episodes")
        case .quality: return L("Quality")
        case .lyrics: return L("Lyrics")
        case .speed: return L("Playback speed")
        case .anime: return L("Anime4K Upscaling")
        case .youTubeInfo: return L("View information")
        }
    }

    var animePanel: some View {
        let detected = model.isAnimeDetected
        let requested = model.animeUpscalingRequested
        let classification = model.request.item.animeClassification(manualOverride: model.animeUpscalingOverride)

        return VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            row(
                L("Anime4K"),
                detail: requested ? L("On") : L("Off"),
                on: requested
            ) {
                let value = !requested
                _ = prefs.setAnimeUpscalingOverride(value, for: model.request.item)
                model.setAnimeUpscalingOverride(value)
            }

            group(L("Detection")) {
                HStack(spacing: EnglobedTheme.Design.space16) {
                    Image(systemName: detected ? "checkmark.circle.fill" : "circle")
                        .font(EnglobedTheme.Design.icon(30, .semibold))
                        .foregroundStyle(detected ? EnglobedTheme.Design.accent : EnglobedTheme.Design.tertiaryText)
                    Text(detected ? L("Anime detected") : L("Not detected as anime"))
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                    Spacer(minLength: EnglobedTheme.Design.space8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if case .anime = classification {
                    panelMessage(L("This title was identified as anime from its metadata (IDs, genres, studio, or origin)."))
                } else if case .unknown = classification {
                    panelMessage(L("Anime detection is inconclusive for this title. You can force Anime4K on or off above."))
                } else {
                    panelMessage(L("This title was not identified as anime. You can force Anime4K on above if needed."))
                }
            }

            if detected && !requested && model.animeUpscalingOverride == nil {
                group(L("Suggestion")) {
                    HStack(spacing: EnglobedTheme.Design.space16) {
                        Image(systemName: "lightbulb.fill")
                            .font(EnglobedTheme.Design.icon(30, .semibold))
                            .foregroundStyle(EnglobedTheme.Design.accent)
                        Text(L("Anime4K can sharpen line art on anime. Enable it above for a crisper picture."))
                            .font(EnglobedTheme.Design.font(.body))
                            .foregroundStyle(EnglobedTheme.Design.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            panelMessage(L("Anime4K upscales anime up to 1080p with a line-art network, for sharper lines. Applies to SDR video only. Changes take effect from the next title."))
        }
    }

    func loadEpisodes() async {
        let item = model.request.item
        guard item.isEpisode, let season = item.parentIndexNumber else { return }
        let seriesID = item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID)
        let addons = session.services.installed
        guard let meta = try? await session.services.metas.meta(type: "series", id: seriesID, addons: addons) else { return }
        episodes = StremioLibraryBridge.episodes(
            from: meta,
            season: season,
            library: session.services.library.item(id: meta.id)
        )
    }

    func stepper(_ value: Double, step: Double, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            CircleGlassButton(
                label: L("Diminuer"),
                systemImage: "minus",
                appearance: .plain,
                size: 68,
                action: { set(value - step) }
            )
            Text(value == 0 ? L("In sync") : MediaFormat.syncOffset(value))
                .font(EnglobedTheme.Design.font(.body, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .monospacedDigit()
                .frame(minWidth: 180)
                .accessibilityLabel(Text(value == 0 ? L("In sync") : MediaFormat.syncOffset(value)))
            CircleGlassButton(
                label: L("Augmenter"),
                systemImage: "plus",
                appearance: .plain,
                size: 68,
                action: { set(value + step) }
            )
            PlayerCapsuleButton(label: L("Reset"), plain: true, action: { set(0) })
                .disabled(value == 0)
        }
    }

    func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            Text(title)
                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            content()
        }
    }

    func panelMessage(_ text: String) -> some View {
        Text(text)
            .font(EnglobedTheme.Design.font(.caption1))
            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            .padding(.horizontal, EnglobedTheme.Design.space8)
            .fixedSize(horizontal: false, vertical: true)
    }

    func row(_ text: String, detail: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        ListRow(
            title: text,
            metadata: detail,
            isSelected: on,
            action: action
        )
    }

    func twitchQualityLabel(_ quality: TwitchStreamQuality) -> String {
        if quality.isAuto { return L("Auto") }
        if quality.isAudioOnly { return L("Audio only") }
        return quality.label
    }

    func twitchQualityDetail(_ quality: TwitchStreamQuality) -> String? {
        if quality.isAuto || quality.isAudioOnly { return nil }
        guard let bandwidth = quality.bandwidth, bandwidth > 0 else { return nil }
        let mbps = Double(bandwidth) / 1_000_000
        return MediaFormat.mbps(mbps)
    }

    func audioDetail(_ track: TrackInfo) -> String? {
        let codecs = ["truehd": "TrueHD", "eac3": "DD+", "ac3": "DD", "dts": "DTS",
                      "aac": "AAC", "flac": "FLAC", "opus": "Opus", "mp3": "MP3", "pcm_s16le": "PCM", "pcm_s24le": "PCM"]
        var parts: [String] = []
        if let codec = codecs[track.codec.lowercased()] { parts.append(codec) }
        if track.isAtmos { parts.append("Atmos") } else if track.isDTSX { parts.append("DTS:X") }
        switch track.channels {
        case 1: parts.append(L("Mono"))
        case 2: parts.append(L("Stereo"))
        case 6: parts.append("5.1")
        case 8: parts.append("7.1")
        case let count where count > 2: parts.append(L("%@ ch", "\(count)"))
        default: break
        }
        if track.isCommentary { parts.append(L("Commentary")) }
        if track.isVisualImpaired { parts.append(L("Audio description")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func label(_ track: TrackInfo) -> String {
        var parts: [String] = []
        if !track.name.isEmpty { parts.append(track.name) }
        if let language = track.language, !language.isEmpty, !track.name.localizedCaseInsensitiveContains(language) {
            parts.append(AppLanguage.locale.localizedString(forLanguageCode: language) ?? language)
        }
        if track.isForced { parts.append(L("Forced")) }
        if track.isExternal { parts.append(L("Addon")) }
        return parts.isEmpty ? L("Track %@", "\(track.id)") : parts.joined(separator: " · ")
    }

    func clock(_ seconds: Double) -> String {
        MediaFormat.clock(seconds: Double(Int(seconds)))
    }
}
