import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
// MARK: - Controls

extension PlayerChrome {
    // MARK: Top

    var topBar: some View {
        HStack(spacing: Theme.px(16)) {
            Image(systemName: "arrow.left").font(Theme.symbol(20, weight: .medium))
            youtubeChannelButton
            if model.request.item.isChannel {
                ChannelLiveOverlay(engine: model.engine, channelId: model.request.item.id, item: model.request.item)
            } else {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(model.request.item.isEpisode ? (model.request.item.seriesName ?? "") : (model.request.item.name ?? ""))
                        .font(Theme.font(Theme.sm, .semibold))
                        .lineLimit(1)
                    if model.request.item.isEpisode {
                        Text(model.request.item.displayTitle)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                    }
                    if let filename = model.request.source.extra?.filename, !filename.isEmpty {
                        Text(filename)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                    // The pause screen: what it's about, while it waits.
                    if model.paused && !model.isLive, let overview = model.overview, !overview.isEmpty {
                        Text(overview)
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(Theme.gray200)
                            .lineLimit(4)
                            .frame(maxWidth: Theme.px(720), alignment: .leading)
                            .padding(.top, Theme.px(10))
                            .transition(.opacity)
                    }
                }
            }
            Spacer()
            HStack(spacing: Theme.px(12)) {
                if !model.isLive {
                    PlayerEndsAtLabel(clock: model.clock, formatTime: prefs.time)
                }
                if prefs.showClock {
                    // The time of day, as the web app's player shows it.
                    TimelineView(.everyMinute) { context in
                        Text(prefs.time(context.date))
                            .font(Theme.font(Theme.sm, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.gray200)
                    }
                }
            }
        }
        .padding(.horizontal, Theme.px(32))
        .padding(.top, Theme.px(28))
        .padding(.bottom, Theme.px(48))
        .background(
            LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom)
        )
    }

    func flashChannelHUD() {
        channelHUD = true
        channelHUDTask?.cancel()
        channelHUDTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            channelHUD = false
        }
    }

    // MARK: Bottom

    /// Direct IPTV (jamais Twitch) : barre programme à la place du trait live.
    var iptvLiveChrome: Bool {
        model.isLive && model.request.item.isChannel && !model.request.item.isTwitchStream
    }

    var previousChannelID: String? {
        guard iptvLiveChrome else { return nil }
        guard let id = ZapHistory.previousId(excluding: model.request.item.id) else { return nil }
        return IPTVStore.shared.channel(id: id) == nil ? nil : id
    }

    var bottomBar: some View {
        VStack(spacing: Theme.px(14)) {
            if iptvLiveChrome {
                LivePlaybackBar(
                    channelId: model.request.item.id,
                    itemChannelNumber: model.request.item.channelNumber
                )
            } else if model.hasYouTubeDVRLiveRange {
                VStack(spacing: Theme.px(8)) {
                    YouTubeDVRTrack(
                        state: model.liveState,
                        focused: focus == .bar,
                        skip: model.skipYouTubeDVR,
                        step: step
                    )
                        .focusable(shown && panel == nil)
                        .focused($focus, equals: .bar)
                        .onMoveCommand { direction in
                            input()
                            switch direction {
                            case .left: model.skipYouTubeDVR(-step)
                            case .right: model.skipYouTubeDVR(step)
                            case .down: focus = .play
                            default: break
                            }
                            wake()
                        }
                    YouTubeDVRTimeLabel(state: model.liveState)
                }
            } else if model.isLive {
                Capsule().fill(Theme.brand500).frame(height: Theme.px(4))
            } else {
                ProgressTrack(
                    clock: model.clock,
                    scrub: model.scrubState,
                    chapters: model.chapters,
                    focused: focus == .bar
                )
                .focusable(shown && panel == nil)
                .focused($focus, equals: .bar)
                .onMoveCommand { direction in
                    input()
                    switch direction {
                    case .left: if !moved(-1) { performSkip(-step) }
                    case .right: if !moved(1) { performSkip(step) }
                    case .down: if !swiping { focus = .play }
                    default: break
                    }
                    wake()
                }
                .onTapGesture { model.togglePause(); wake() }
                // Floats over the bar, so the controls stay where they are while it shows.
                .overlay(alignment: .bottomLeading) {
                    ScrubPreviewOverlay(clock: model.clock, scrub: model.scrubState, chapters: model.chapters)
                }
            }
            HStack(spacing: Theme.px(8)) {
                Button { model.togglePause() } label: {
                    Image(systemName: model.paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(BigPlayStyle(caption: iptvLiveChrome ? (model.paused ? L("Lecture") : L("Pause")) : nil))
                .focused($focus, equals: .play)
                .prefersDefaultFocus(shown && panel == nil && !channelBrowserOpen, in: playerScope)
                .accessibilityLabel(Text(model.paused ? L("Lecture") : L("Pause")))
                if previousChannelID != nil {
                    Button { previousChannel() } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(ControlIconStyle(caption: L("Chaîne précédente")))
                    .focused($focus, equals: .previous)
                    .frame(minWidth: 66, minHeight: 66)
                    .accessibilityLabel(Text(L("Chaîne précédente")))
                }
                if model.isLive, !iptvLiveChrome {
                    Text(L("LIVE"))
                        .font(Theme.font(Theme.sm, .bold))
                        .padding(.horizontal, Theme.px(10))
                        .padding(.vertical, Theme.px(4))
                        .background(Color.red.opacity(0.85), in: Capsule())
                        .padding(.leading, Theme.px(12))
                        .accessibilityLabel(Text(L("EN DIRECT")))
                    YouTubeReturnToLiveButton(
                        state: model.liveState,
                        isEnabled: model.isYouTubeDVRPlayback,
                        focus: $focus,
                        action: model.returnToYouTubeLive
                    )
                    if isTwitchPlayback {
                        if model.twitchQualities.count > 1 {
                            Button { open(.quality) } label: {
                                Text(model.twitchQualityShortLabel)
                            }
                            .buttonStyle(SoftPillStyle())
                            .focused($focus, equals: .quality)
                            .padding(.leading, Theme.px(8))
                            .accessibilityLabel(Text(L("Quality")))
                        }
                        Button {
                            showTwitchChat.toggle()
                            prefs.set("twitchChat", showTwitchChat ? "1" : "0", fallback: "0")
                            if showTwitchChat, let login = model.request.item.twitchLogin {
                                twitchChat.connect(channel: login)
                            } else {
                                twitchChat.disconnect()
                            }
                        } label: {
                            Image(systemName: showTwitchChat ? "bubble.left.and.bubble.right.fill" : "bubble.left.and.bubble.right")
                        }
                        .buttonStyle(ControlIconStyle(caption: L("Chat")))
                        .padding(.leading, Theme.px(8))
                        .accessibilityLabel(Text(L("Chat")))
                    }
                } else if !model.isLive {
                    Button { performSkip(-step) } label: { Image(systemName: "gobackward.\(prefs.seekStep)") }
                        .buttonStyle(ControlIconStyle(caption: L("Back")))
                        .focused($focus, equals: .back)
                        .accessibilityLabel(Text(L("Back")))
                    Button { performSkip(step) } label: { Image(systemName: "goforward.\(prefs.seekStep)") }
                        .buttonStyle(ControlIconStyle(caption: L("Forward")))
                        .focused($focus, equals: .forward)
                        .accessibilityLabel(Text(L("Forward")))
                    PlaybackTimeLabel(
                        clock: model.clock,
                        scrub: model.scrubState,
                        showTimeLeft: prefs.showTimeLeft
                    )
                    .padding(.leading, Theme.px(12))
                }
                Spacer()
                if model.canConfigureAnimeUpscaling {
                    PlayerAnimeControl(model: model, focus: $focus, openPanel: { open(.anime) })
                        .padding(.trailing, Theme.px(8))
                }
                youtubeQualityButton
                youtubePlaybackRateButton
                if model.request.isYouTubePlayback, !model.request.isMusicPlayback {
                    Button { open(.youTubeInfo) } label: { Image(systemName: "info.circle") }
                        .buttonStyle(ControlIconStyle(caption: L("View information")))
                        .focused($focus, equals: .youTubeInfo)
                        .accessibilityLabel(Text(L("View information")))
                }
                if model.request.item.isEpisode {
                    Button { open(.episodes) } label: { Image(systemName: "list.and.film") }
                        .buttonStyle(ControlIconStyle(caption: L("Episodes")))
                        .focused($focus, equals: .episodes)
                        .accessibilityLabel(Text(L("Episodes")))
                }
                // Audio and subtitles each have their own button, so a long subtitle list doesn't
                // bury the audio tracks.
                if !model.isYouTubeAdvancedPlayback || model.canSelectYouTubeAudioTracks {
                    Button { open(.audio) } label: { Image(systemName: "speaker.wave.2") }
                        .buttonStyle(ControlIconStyle(caption: L("Audio")))
                        .focused($focus, equals: .audio)
                        .accessibilityLabel(Text(L("Audio")))
                }
                Button { open(.tracks) } label: { Image(systemName: "captions.bubble") }
                    .buttonStyle(ControlIconStyle(caption: L("Subtitles")))
                    .focused($focus, equals: .tracks)
                    .accessibilityLabel(Text(L("Subtitles")))
                if !model.isLive {
                    Button { open(.sync) } label: { Image(systemName: "timer") }
                        .buttonStyle(ControlIconStyle(caption: L("Sync")))
                        .focused($focus, equals: .sync)
                        .accessibilityLabel(Text(L("Sync")))
                }
                if !model.chapters.isEmpty {
                    Button { open(.chapters) } label: { Image(systemName: "list.bullet") }
                        .buttonStyle(ControlIconStyle(caption: L("Chapters")))
                        .focused($focus, equals: .chapters)
                        .accessibilityLabel(Text(L("Chapters")))
                }
                if !model.lyrics.isEmpty {
                    Button { open(.lyrics) } label: { Image(systemName: "text.quote") }
                        .buttonStyle(ControlIconStyle(caption: L("Lyrics")))
                        .focused($focus, equals: .lyrics)
                        .accessibilityLabel(Text(L("Lyrics")))
                }
                if !model.request.isYouTubePlayback || model.request.isMusicPlayback {
                    Button { stats.toggle() } label: { Image(systemName: stats ? "chart.bar.fill" : "chart.bar") }
                        .buttonStyle(ControlIconStyle(caption: L("Stats")))
                        .focused($focus, equals: .stats)
                        .accessibilityLabel(Text(L("Stats")))
                }
            }
            .focusSection()
        }
        // Where the controls start, which the subtitles are kept above while they show.
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { top in
            controlsTop = top
            if shown { model.liftSubtitles(liftShare) }
        }
        .padding(.horizontal, Theme.px(20))
        .padding(.bottom, Theme.px(16))
        .padding(.top, Theme.px(64))
        .background(
            LinearGradient(colors: [.black.opacity(0.9), .black.opacity(0.5), .clear], startPoint: .bottom, endPoint: .top)
        )
    }

    func failureCard(_ failure: String) -> some View {
        let isChannel = model.request.item.isChannel
        let title = isChannel ? L("This channel didn't play") : L("This version didn't play")
        let parts = IPTVPlayFailureDisplay.split(failure)
        let detail = parts.detail
        let code = parts.code
        let showDetail = Self.shouldShowFailureDetail(detail, title: title)
        return VStack(spacing: Theme.px(12)) {
            Text(title)
                .font(Theme.font(Theme.xl, .semibold))
            if showDetail {
                Text(detail)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
                    .multilineTextAlignment(.center)
            }
            if let code, !code.isEmpty {
                Text(code)
                    .font(Theme.mono(16, weight: .medium))
                    .foregroundStyle(Theme.gray200)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isStaticText)
            }
            HStack(spacing: Theme.px(12)) {
                Button(L("Try again")) {
                    if isChannel {
                        model.retryLiveLoad()
                    } else {
                        Task { await model.retryPlayback() }
                    }
                    wake()
                }
                .buttonStyle(SoftPillStyle())
                Button(L("Back")) { close() }
                    .buttonStyle(SoftPillStyle())
            }
            .focusSection()
            if isChannel {
                Text(L("Press Back to leave. You can also change channel with Up or Down."))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
            }
        }
        .padding(Theme.px(32))
        .frame(maxWidth: Theme.px(560))
        .background(Color(white: 17 / 255).opacity(0.95), in: .rect(cornerRadius: Theme.px(16)))
        .onMoveCommand { direction in
            guard isChannel else { return }
            switch direction {
            case .up: changeChannel(-1)
            case .down: changeChannel(1)
            default: break
            }
        }
    }

    /// Évite de répéter le titre (« …lue » / « …lue. »).
    static func shouldShowFailureDetail(_ detail: String, title: String) -> Bool {
        guard !detail.isEmpty else { return false }
        let trim: (String) -> String = {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        }
        return trim(detail).caseInsensitiveCompare(trim(title)) != .orderedSame
    }

    /// The seek step the settings choose, in seconds.
    var step: Double { Double(prefs.seekStep) }
}

func playerClockLabel(_ seconds: Double) -> String {
    MediaFormat.clock(seconds: seconds)
}

/// Labels temps — abonnés à l’horloge / scrub seulement.
struct PlaybackTimeLabel: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let showTimeLeft: Bool

    var body: some View {
        let at = scrub.target ?? clock.position
        HStack(spacing: 0) {
            Text(playerClockLabel(at))
            Text(showTimeLeft
                 ? " / -" + playerClockLabel(max(clock.duration - at, 0))
                 : " / " + playerClockLabel(clock.duration))
                .foregroundStyle(Theme.gray400)
        }
        .font(Theme.font(Theme.sm, .medium))
        .monospacedDigit()
    }
}

/// The bar across the bottom: played in the accent, held ahead lighter, gaps at chapter starts.
struct ProgressTrack: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let chapters: [PlayerChapter]
    let focused: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let share = { (seconds: Double) -> CGFloat in
                clock.duration > 0 ? CGFloat(min(max(seconds / clock.duration, 0), 1)) * width : 0
            }
            let playhead = scrub.target ?? clock.position
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(.white.opacity(0.35)).frame(width: share(clock.buffered))
                Capsule().fill(Theme.ring).frame(width: share(playhead))
                ForEach(chapters.dropFirst(), id: \.id) { chapter in
                    Rectangle()
                        .fill(Color.black)
                        .frame(width: Theme.px(3))
                        .offset(x: share(chapter.start) - Theme.px(1.5))
                }
                Circle()
                    .fill(.white)
                    .frame(width: Theme.px(14), height: Theme.px(14))
                    .offset(x: share(playhead) - Theme.px(7))
                    .opacity(focused || scrub.target != nil ? 1 : 0)
            }
            .frame(height: focused ? Theme.px(8) : Theme.px(4))
            .frame(maxHeight: .infinity)
        }
        .frame(height: Theme.px(16))
        .animation(Motion.ease(Motion.fast), value: focused)
        // Progression : linéaire court, hors scrub (évite de lutter contre le doigt/focus).
        .animation(
            scrub.target == nil ? Motion.linear(Motion.fast) : nil,
            value: clock.position
        )
        .accessibilityElement()
        .accessibilityValue(Text(progressAccessibilityValue))
    }

    var progressAccessibilityValue: String {
        let playhead = scrub.target ?? clock.position
        let percent: Int
        if clock.duration > 0 {
            percent = Int((min(max(playhead / clock.duration, 0), 1) * 100).rounded())
        } else {
            percent = 0
        }
        return "\(percent) %"
    }
}

/// Vignette scrub isolée — ne reconstruit pas toute la chrome quand `preview` arrive.
struct ScrubPreviewOverlay: View {
    @Bindable var clock: PlayerClock
    @Bindable var scrub: PlayerScrubState
    let chapters: [PlayerChapter]

    private static let previewWidth = Theme.px(240)
    private static let previewHeight = Theme.px(210)

    var body: some View {
        if let target = scrub.target {
            GeometryReader { geometry in
                let width = geometry.size.width
                let at = clock.duration > 0 ? CGFloat(min(max(target / clock.duration, 0), 1)) * width : 0
                let x = min(max(at - Self.previewWidth / 2, 0), max(width - Self.previewWidth, 0))
                let chapterTitle = ChapterAtPosition.title(
                    chapters: chapters.map { ChapterStart(title: $0.name, start: $0.start) },
                    at: target
                )
                VStack(spacing: Theme.px(6)) {
                    if let image = scrub.preview {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: Self.previewWidth, height: Self.previewWidth * 9 / 16)
                            .background(Color.black)
                            .clipShape(.rect(cornerRadius: Theme.px(8)))
                            .overlay {
                                RoundedRectangle(cornerRadius: Theme.px(8))
                                    .stroke(.white.opacity(0.6), lineWidth: Theme.px(1.5))
                            }
                    }
                    VStack(spacing: Theme.px(2)) {
                        HStack(spacing: Theme.px(8)) {
                            Text(playerClockLabel(target)).monospacedDigit()
                            if scrub.speed != 0 {
                                HStack(spacing: Theme.px(4)) {
                                    Image(systemName: scrub.speed > 0 ? "forward.fill" : "backward.fill")
                                    Text(verbatim: "\(abs(scrub.speed))×").monospacedDigit()
                                }
                                .foregroundStyle(Theme.gray200)
                            }
                        }
                        if let chapterTitle, !chapterTitle.isEmpty {
                            Text(chapterTitle)
                                .font(Theme.font(Theme.sm, .medium))
                                .foregroundStyle(Theme.gray200)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: Self.previewWidth - Theme.px(24))
                        }
                    }
                    .font(Theme.font(Theme.base, .semibold))
                    .padding(.horizontal, Theme.px(12))
                    .padding(.vertical, Theme.px(5))
                    .background(.black.opacity(0.7), in: Capsule())
                }
                .frame(width: Self.previewWidth, height: Self.previewHeight, alignment: .bottom)
                .offset(x: x, y: -Self.previewHeight - Theme.px(8))
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

/// The skip button over the video: white on dark, filling white with focus.
struct SkipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.base, .semibold))
                .foregroundStyle(focused ? .black : .white)
                .padding(.horizontal, Theme.px(18))
                .frame(height: Theme.px(44))
                .background(focused ? Color.white : Color.black.opacity(0.65), in: Capsule())
                .overlay { Capsule().stroke(.white.opacity(focused ? 0 : 0.4), lineWidth: Theme.px(1)) }
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}

/// The big white play button.
struct BigPlayStyle: ButtonStyle {
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, caption: caption)
    }

    struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label
        let caption: String?

        var body: some View {
            VStack(spacing: Theme.px(4)) {
                label
                    .font(Theme.symbol(20, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: Theme.px(52), height: Theme.px(52))
                    .background { Circle().fill(.white) }
                    .focusLift(.button)
                if let caption {
                    Text(caption)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(focused ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
            .modifier(PlayerControlA11yLabel(caption: caption))
        }
    }
}

/// A bare icon in the control row, lit and ringed when focused ; libellé 24 pt au focus.
struct ControlIconStyle: ButtonStyle {
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, caption: caption)
    }

    struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let caption: String?

        var body: some View {
            VStack(spacing: Theme.px(4)) {
                label
                    .font(Theme.symbol(22, weight: .regular))
                    .foregroundStyle(focused ? Color.white : Color.white.opacity(0.85))
                    .frame(width: Theme.px(44), height: Theme.px(44))
                    .background {
                        Circle().fill(focused ? Color.white.opacity(0.16) : .clear)
                    }
                    .focusRing(focused)
                if let caption {
                    Text(caption)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(focused ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
            .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
            .modifier(PlayerControlA11yLabel(caption: caption))
        }
    }
}

struct PlayerControlA11yLabel: ViewModifier {
    let caption: String?
    func body(content: Content) -> some View {
        if let caption {
            content.accessibilityLabel(Text(caption))
        } else {
            content
        }
    }
}
