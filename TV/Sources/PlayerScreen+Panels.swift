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
    @FocusState private var focusedRow: String?
    @Namespace private var panelScope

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
                        focus: $focusedRow,
                        verticalPadding: EnglobedTheme.Design.space64
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                            switch panel {
                            case .tracks:
                                if model.isYouTubeAdvancedPlayback {
                                    row(
                                        model.youTubeAutomaticTrackLabel,
                                        on: !model.youTubePreferences.hasExplicitSubtitlePreference,
                                        focusID: "tracks:automatic"
                                    ) {
                                        model.clearYouTubeSubtitlePreference()
                                    }
                                }
                                row(
                                    L("Off"),
                                    on: model.isYouTubeAdvancedPlayback
                                        ? model.youTubePreferences.hasExplicitSubtitlePreference
                                            && !model.youTubePreferences.subtitlesEnabled
                                        : model.activeSubtitle == nil,
                                    focusID: "tracks:off"
                                ) { model.selectSubtitle(nil) }
                                ForEach(listedSubtitles) { track in
                                    row(
                                        label(track),
                                        on: track.id == model.activeSubtitle,
                                        focusID: "tracks:\(track.id)"
                                    ) {
                                        model.selectSubtitle(track.id)
                                    }
                                }
                                if listedSubtitles.count < model.subtitleTracks.count {
                                    row(L("More languages"), on: false, focusID: "tracks:more") {
                                        allLanguages = true
                                        focusedRow = initialFocusID
                                    }
                                }
                                if let fallback = model.youTubeSubtitleTrackFallbackMessage {
                                    panelMessage(fallback)
                                }
                            case .audio:
                                if model.isYouTubeAdvancedPlayback, !model.canSelectYouTubeAudioTracks {
                                    panelMessage(
                                        model.youTubeAudioSelectionUnavailableMessage,
                                        focusID: "audio:unavailable"
                                    )
                                } else {
                                    if model.isYouTubeAdvancedPlayback {
                                        row(
                                            model.youTubeAutomaticTrackLabel,
                                            on: model.youTubePreferences.audioTrack == nil,
                                            focusID: "audio:automatic"
                                        ) {
                                            model.clearYouTubeAudioPreference()
                                        }
                                    }
                                    if model.audioTracks.isEmpty {
                                        panelMessage(L("This version has one audio track."), focusID: "audio:empty")
                                    }
                                    ForEach(model.audioTracks) { track in
                                        row(
                                            label(track),
                                            detail: audioDetail(track),
                                            on: track.id == model.activeAudio,
                                            focusID: "audio:\(track.id)"
                                        ) {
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
                                    .focused($focusedRow, equals: "chapters:\(chapter.id)")
                                }
                            case .sync:
                                group(L("Subtitles")) {
                                    stepper(model.subtitleDelay, id: "subtitles", step: 0.1) {
                                        model.setSubtitleDelay($0)
                                    }
                                }
                                group(L("Audio")) {
                                    stepper(model.audioDelay, id: "audio", step: 0.05) {
                                        model.setAudioDelay($0)
                                    }
                                }
                                panelMessage(L("Later shows subtitles, or plays the sound, after the picture; earlier, before it. Kept for this title."))
                            case .episodes:
                                if episodes.isEmpty {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                        .focusable()
                                        .focused($focusedRow, equals: "episodes:loading")
                                }
                                ForEach(episodes) { episode in
                                    row(
                                        episode.displayTitle,
                                        detail: episode.userData?.played == true ? L("Watched") : episode.timeLeft,
                                        on: episode.id == model.request.item.id,
                                        focusID: "episodes:\(episode.id)"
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
                                            on: quality.id == model.selectedTwitchQualityID,
                                            focusID: "quality:\(quality.id)"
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
                                    row(
                                        youTubePlaybackRateLabel(rate),
                                        on: model.speed == rate,
                                        focusID: "speed:\(rate)"
                                    ) {
                                        chooseYouTubePlaybackRate(rate)
                                    }
                                }
                            case .youTubeInfo:
                                YouTubePlayerInfoPanel(model: model, play: play, focus: $focusedRow)
                            case .anime:
                                animePanel
                            }
                        }
                        .padding(EnglobedTheme.Design.space40)
                    }
                }
            }
        }
        .focusScope(panelScope)
        .defaultFocus($focusedRow, initialFocusID)
        .task(id: panel) {
            focusedRow = initialFocusID
            if panel == .episodes { await loadEpisodes() }
        }
        .onChange(of: episodes.map(\.id)) { _, _ in
            guard panel == .episodes else { return }
            let ids = Set(episodes.map { "episodes:\($0.id)" })
            if let focusedRow, ids.contains(focusedRow) { return }
            focusedRow = initialFocusID
        }
    }

    private var initialFocusID: String? {
        switch panel {
        case .tracks:
            if model.isYouTubeAdvancedPlayback,
               !model.youTubePreferences.hasExplicitSubtitlePreference {
                return "tracks:automatic"
            }
            if model.isYouTubeAdvancedPlayback,
               model.youTubePreferences.hasExplicitSubtitlePreference,
               !model.youTubePreferences.subtitlesEnabled {
                return "tracks:off"
            }
            if let active = model.activeSubtitle,
               listedSubtitles.contains(where: { $0.id == active }) {
                return "tracks:\(active)"
            }
            if !model.isYouTubeAdvancedPlayback, model.activeSubtitle == nil {
                return "tracks:off"
            }
            return listedSubtitles.first.map { "tracks:\($0.id)" } ?? "tracks:off"
        case .audio:
            if model.isYouTubeAdvancedPlayback, !model.canSelectYouTubeAudioTracks {
                return "audio:unavailable"
            }
            if model.isYouTubeAdvancedPlayback, model.youTubePreferences.audioTrack == nil {
                return "audio:automatic"
            }
            if let active = model.activeAudio,
               model.audioTracks.contains(where: { $0.id == active }) {
                return "audio:\(active)"
            }
            if let first = model.audioTracks.first {
                return "audio:\(first.id)"
            }
            return model.isYouTubeAdvancedPlayback ? "audio:automatic" : "audio:empty"
        case .chapters:
            let current = model.chapters.last { $0.start <= model.clock.position }
            return (current ?? model.chapters.first).map { "chapters:\($0.id)" }
        case .sync:
            return "sync:subtitles:minus"
        case .episodes:
            if episodes.isEmpty { return "episodes:loading" }
            if episodes.contains(where: { $0.id == model.request.item.id }) {
                return "episodes:\(model.request.item.id)"
            }
            return episodes.first.map { "episodes:\($0.id)" }
        case .quality:
            if model.request.isYouTubePlayback {
                if model.request.youtubeMaximumHeight == nil { return "quality:auto" }
                if let selected = model.request.youtubeSelectedQualityID {
                    return "quality:\(selected)"
                }
                return model.youtubeQualityOptions.first.map { "quality:\($0.id)" } ?? "quality:auto"
            }
            if let selected = model.selectedTwitchQualityID {
                return "quality:\(selected)"
            }
            return model.twitchQualities.first.map { "quality:\($0.id)" }
        case .lyrics:
            return currentLyricID ?? model.lyrics.first?.id
        case .speed:
            if model.youTubePlaybackRates.contains(model.speed) {
                return "speed:\(model.speed)"
            }
            return model.youTubePlaybackRates.first.map { "speed:\($0)" }
        case .youTubeInfo:
            return "info:title"
        case .anime:
            return "anime"
        }
    }

    private var currentLyricID: String? {
        let position = model.clock.position
        var current: String?
        for line in model.lyrics {
            guard let start = line.startSeconds else { continue }
            if start <= position {
                current = line.id
            } else {
                break
            }
        }
        return current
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
        let requested = model.animeUpscalingOverride ?? model.animeUpscalingRequested
        let classification = model.request.item.animeClassification(manualOverride: nil)

        return VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            row(
                L("Anime4K"),
                detail: requested ? L("On") : L("Off"),
                on: requested,
                focusID: "anime"
            ) {
                let value = !requested
                _ = prefs.setAnimeUpscalingOverride(value, for: model.request.item)
                model.setAnimeUpscalingOverride(value)
            }

            panelMessage(L("Anime4K upscales anime up to 1080p with a line-art network, for sharper lines. Applies to SDR video only. Changes take effect from the next title."))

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

    func stepper(_ value: Double, id: String, step: Double, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            CircleGlassButton(
                label: L("Diminuer"),
                systemImage: "minus",
                appearance: .plain,
                size: 68,
                action: { set(value - step) }
            )
            .focused($focusedRow, equals: "sync:\(id):minus")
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
            .focused($focusedRow, equals: "sync:\(id):plus")
            PlayerCapsuleButton(label: L("Reset"), plain: true, action: { set(0) })
                .disabled(value == 0)
                .focused($focusedRow, equals: "sync:\(id):reset")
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

    @ViewBuilder
    func panelMessage(_ text: String, focusID: String? = nil) -> some View {
        let message = Text(text)
            .font(EnglobedTheme.Design.font(.caption1))
            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            .padding(.horizontal, EnglobedTheme.Design.space8)
            .fixedSize(horizontal: false, vertical: true)
        if let focusID {
            message
                .focusable()
                .focused($focusedRow, equals: focusID)
        } else {
            message
        }
    }

    func row(
        _ text: String,
        detail: String? = nil,
        on: Bool,
        focusID: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let id = focusID ?? text
        ListRow(
            title: text,
            metadata: detail,
            isSelected: on,
            action: action
        )
        .focused($focusedRow, equals: id)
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
