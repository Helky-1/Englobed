import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
// MARK: - Panels

struct PlayerPanelView: View {
    @Environment(Session.self) private var session
    @Bindable var model: PlayerModel
    let panel: PlayerPanel
    /// Plays another episode, from the Episodes panel.
    let play: (Item) -> Void
    let done: () -> Void
    @State private var episodes: [Item] = []
    @Environment(Preferences.self) private var prefs
    /// Subtitles in other languages, which List only my languages keeps under More languages.
    @State private var allLanguages = false

    /// The subtitles listed: with List only my languages, those in the user's languages, without a
    /// language, and the one on; the rest wait under More languages.
    var listedSubtitles: [TrackInfo] {
        guard prefs.listOnlyMyLanguages == true, !allLanguages else { return model.subtitleTracks }
        let mine = model.tracks.subtitleLanguages
        return model.subtitleTracks.filter { track in
            track.id == model.activeSubtitle || LanguageCodes.normal(track.language) == nil
                || mine.contains { LanguageCodes.same($0, track.language) }
        }
    }

    var body: some View {
        Group {
            // Paroles : panneau dédié (son propre ScrollView + auto-scroll),
            // qui court-circuite la liste ci-dessous.
            if panel == .lyrics {
                LyricsPanelView(model: model)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.px(20)) {
                        switch panel {
                case .tracks:
                    group(L("Subtitles")) {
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
                            row(label(track), on: track.id == model.activeSubtitle) { model.selectSubtitle(track.id) }
                        }
                        if listedSubtitles.count < model.subtitleTracks.count {
                            row(L("More languages"), on: false) { allLanguages = true }
                        }
                        if let fallback = model.youTubeSubtitleTrackFallbackMessage {
                            Text(fallback)
                                .font(Theme.font(Theme.sm))
                                .foregroundStyle(Theme.gray400)
                                .padding(.horizontal, Theme.px(12))
                                .focusable()
                        }
                    }
                case .audio:
                    group(L("Audio")) {
                        if model.isYouTubeAdvancedPlayback, !model.canSelectYouTubeAudioTracks {
                            Text(model.youTubeAudioSelectionUnavailableMessage)
                                .font(Theme.font(Theme.sm))
                                .foregroundStyle(Theme.gray400)
                                .padding(.horizontal, Theme.px(12))
                                .focusable()
                        } else {
                            if model.isYouTubeAdvancedPlayback {
                                row(model.youTubeAutomaticTrackLabel, on: model.youTubePreferences.audioTrack == nil) {
                                    model.clearYouTubeAudioPreference()
                                }
                            }
                            if model.audioTracks.isEmpty {
                                Text(L("This version has one audio track."))
                                    .font(Theme.font(Theme.sm))
                                    .foregroundStyle(Theme.gray400)
                                    .padding(.horizontal, Theme.px(12))
                                    .focusable()
                            }
                            ForEach(model.audioTracks) { track in
                                row(label(track), detail: audioDetail(track), on: track.id == model.activeAudio) {
                                    model.selectAudio(track.id)
                                }
                            }
                            if let fallback = model.youTubeAudioTrackFallbackMessage {
                                Text(fallback)
                                    .font(Theme.font(Theme.sm))
                                    .foregroundStyle(Theme.gray400)
                                    .padding(.horizontal, Theme.px(12))
                                    .focusable()
                            }
                        }
                    }
                case .chapters:
                    group(L("Chapters")) {
                        ForEach(model.chapters, id: \.id) { chapter in
                            ChapterRow(model: model, chapter: chapter, time: clock(chapter.start)) {
                                model.seek(to: chapter.start)
                                done()
                            }
                        }
                    }
                case .sync:
                    group(L("Subtitles")) {
                        stepper(model.subtitleDelay, step: 0.1) { model.setSubtitleDelay($0) }
                    }
                    group(L("Audio")) {
                        stepper(model.audioDelay, step: 0.05) { model.setAudioDelay($0) }
                    }
                    Text(L("Later shows subtitles, or plays the sound, after the picture; earlier, before it. Kept for this title."))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                case .episodes:
                    group(model.request.item.parentIndexNumber.map { L("Season %@", "\($0)") } ?? L("Episodes")) {
                        if episodes.isEmpty { ProgressView().frame(maxWidth: .infinity) }
                        ForEach(episodes) { episode in
                            row(episode.displayTitle, detail: episode.userData?.played == true ? L("Watched") : episode.timeLeft,
                                on: episode.id == model.request.item.id) {
                                if episode.id != model.request.item.id { play(episode) }
                            }
                        }
                    }
                case .quality:
                    if model.request.isYouTubePlayback {
                        youtubeQualityGroup
                    } else {
                        group(L("Quality")) {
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
                    }
                case .lyrics:
                    // Court-circuité par le Group ci-dessus (panneau dédié).
                    EmptyView()
                case .speed:
                    group(L("Playback speed")) {
                        ForEach(model.youTubePlaybackRates, id: \.self) { rate in
                            row(youTubePlaybackRateLabel(rate), on: model.speed == rate) {
                                chooseYouTubePlaybackRate(rate)
                            }
                        }
                    }
                case .youTubeInfo:
                    YouTubePlayerInfoPanel(model: model, play: play)
                case .anime:
                    animePanel
                }
            }
            .padding(Theme.px(20))
        }
        }
        }
        .frame(width: panel == .lyrics || panel == .youTubeInfo ? Theme.px(560) : (panel == .anime ? Theme.px(480) : Theme.px(400)))
        .frame(maxHeight: .infinity)
        .background(Color(white: 11 / 255).opacity(0.95))
        .focusSection()
        .onExitCommand(perform: done)
        .task(id: panel) { if panel == .episodes { await loadEpisodes() } }
    }

    // MARK: - Anime4K Panel

    var animePanel: some View {
        let detected = model.isAnimeDetected
        let requested = model.animeUpscalingRequested
        let classification = model.request.item.animeClassification(manualOverride: model.animeUpscalingOverride)

        return VStack(alignment: .leading, spacing: Theme.px(20)) {
            group(L("Anime4K Upscaling")) {
                row(
                    L("Anime4K"),
                    detail: requested ? L("On") : L("Off"),
                    on: requested
                ) {
                    let value = !requested
                    _ = prefs.setAnimeUpscalingOverride(value, for: model.request.item)
                    model.setAnimeUpscalingOverride(value)
                }
            }

            group(L("Detection")) {
                HStack(spacing: Theme.px(10)) {
                    Image(systemName: detected ? "checkmark.circle.fill" : "circle")
                        .font(Theme.symbol(14, weight: .semibold))
                        .foregroundStyle(detected ? Theme.brand500 : Theme.gray400)
                    Text(detected ? L("Anime detected") : L("Not detected as anime"))
                        .font(Theme.font(Theme.xs))
                    Spacer(minLength: Theme.px(8))
                }
                .padding(.horizontal, Theme.px(12))
                .frame(height: Theme.px(40))
                .frame(maxWidth: .infinity, alignment: .leading)

                if case .anime = classification {
                    Text(L("This title was identified as anime from its metadata (IDs, genres, studio, or origin)."))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .fixedSize(horizontal: false, vertical: true)
                } else if case .unknown = classification {
                    Text(L("Anime detection is inconclusive for this title. You can force Anime4K on or off above."))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(L("This title was not identified as anime. You can force Anime4K on above if needed."))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if detected && !requested && model.animeUpscalingOverride == nil {
                group(L("Suggestion")) {
                    HStack(spacing: Theme.px(10)) {
                        Image(systemName: "lightbulb.fill")
                            .font(Theme.symbol(14, weight: .semibold))
                            .foregroundStyle(Theme.brand500)
                        Text(L("Anime4K can sharpen line art on anime. Enable it above for a crisper picture."))
                            .font(Theme.font(Theme.xs))
                            .foregroundStyle(Theme.gray200)
                    }
                    .padding(.horizontal, Theme.px(12))
                    .padding(.vertical, Theme.px(8))
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(L("Anime4K upscales anime up to 1080p with a line-art network, for sharper lines. Applies to SDR video only. Changes take effect from the next title."))
                .font(Theme.font(Theme.xs))
                .foregroundStyle(Theme.gray400)
                .padding(.horizontal, Theme.px(12))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Épisodes de la saison courante via meta Stremio.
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

    /// Earlier, the value, later, and back to zero.
    func stepper(_ value: Double, step: Double, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: Theme.px(8)) {
            Button { set(value - step) } label: { Image(systemName: "minus") }
                .buttonStyle(ControlIconStyle(caption: L("Diminuer")))
                .accessibilityLabel(Text(L("Diminuer")))
            Text(value == 0 ? L("In sync") : MediaFormat.syncOffset(value))
                .font(Theme.font(Theme.base, .semibold))
                .monospacedDigit()
                .frame(minWidth: Theme.px(110))
                .accessibilityLabel(Text(value == 0 ? L("In sync") : MediaFormat.syncOffset(value)))
            Button { set(value + step) } label: { Image(systemName: "plus") }
                .buttonStyle(ControlIconStyle(caption: L("Augmenter")))
                .accessibilityLabel(Text(L("Augmenter")))
            Button(L("Reset")) { set(0) }
                .buttonStyle(SoftPillStyle())
                .disabled(value == 0)
                .accessibilityLabel(Text(L("Reset")))
        }
        .padding(.horizontal, Theme.px(8))
    }

    func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            Text(title)
                .font(Theme.font(Theme.sm, .semibold))
                .foregroundStyle(Theme.gray400)
                .padding(.horizontal, Theme.px(12))
                .padding(.bottom, Theme.px(4))
            content()
        }
    }

    func row(_ text: String, detail: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.px(10)) {
                Image(systemName: "checkmark")
                    .font(Theme.symbol(13, weight: .semibold))
                    .opacity(on ? 1 : 0)
                Text(text).font(Theme.font(Theme.xs)).lineLimit(1)
                Spacer(minLength: Theme.px(8))
                if let detail {
                    Text(detail).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400).monospacedDigit()
                }
            }
            .padding(.horizontal, Theme.px(12))
            .frame(height: Theme.px(40))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PanelRowStyle())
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

    /// What tells audio tracks apart besides their language: the format, channels, Atmos or DTS:X,
    /// and commentary or audio description.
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

struct PanelRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label)
    }

    struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label

        var body: some View {
            label
                .foregroundStyle(focused ? Color.black : Color.white)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                        .fill(focused ? Color.white : Color.clear)
                )
        }
    }
}

/// A chapter with its picture: the server's, else a frame or trickplay thumbnail the model makes.
struct ChapterRow: View {
    @Bindable var model: PlayerModel
    let chapter: PlayerChapter
    let time: String
    let action: () -> Void
    @State private var picture: CGImage?

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.px(12)) {
                ZStack {
                    Color(white: 0.12)
                    if let url = chapter.image {
                        CachedImage(url: url) { phase in
                            if case .success(let image) = phase { image.resizable().aspectRatio(contentMode: .fill) }
                        }
                    } else if let picture {
                        Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    }
                }
                .frame(width: Theme.px(112), height: Theme.px(63))
                .clipShape(.rect(cornerRadius: Theme.px(6)))
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(chapter.name.isEmpty ? L("Chapter %@", "\(chapter.id + 1)") : chapter.name)
                        .font(Theme.font(Theme.xs)).lineLimit(2)
                    Text(time).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400).monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.px(8))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PanelRowStyle())
        .task(id: chapter.id) {
            // A little in, past a chapter's opening black.
            if chapter.image == nil { picture = await model.picture(at: chapter.start + 2) }
        }
    }
}
