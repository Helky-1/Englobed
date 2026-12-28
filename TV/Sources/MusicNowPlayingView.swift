import SwiftUI
import YouTubeMusicKit

struct MusicNowPlayingView: View {
    let initialRequest: PlayRequest
    let close: () -> Void
    let openQueue: (() -> Void)?

    @Environment(MusicPlaybackSession.self) private var playback
    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @FocusState private var focus: MusicNowPlayingFocus?
    @State private var chooser: Chooser?
    @State private var focusAfterChooser: MusicNowPlayingFocus = .play
    @State private var needsInitialFocus = true

    var body: some View {
        Group {
            if prefs.youtubeMusicLegacyNowPlaying {
                legacyContent
            } else {
                roadmapContent
            }
        }
        .task(id: initialRequest.id) {
            await start()
        }
        .onDisappear {
            playback.setFullScreenPresented(false)
        }
        .onChange(of: playback.model?.request.id) { _, _ in
            restoreFocusIfNeeded()
        }
        .onChange(of: playback.failureMessage) { _, _ in
            restoreFocusIfNeeded()
        }
        .onChange(of: playback.model?.failure) { _, _ in
            restoreFocusIfNeeded()
        }
        .onChange(of: playback.phase) { _, _ in
            restoreFocusIfNeeded()
        }
        .onExitCommand(perform: dismiss)
        .onPlayPauseCommand(perform: playPauseAction)
    }

    private var legacyContent: some View {
        ZStack {
            MusicNowPlayingBackground(item: backgroundItem)
            VStack(spacing: MediaTheme.contentSpacing) {
                HStack(spacing: MediaTheme.contentSpacing) {
                    Button(L("Back"), systemImage: "chevron.backward", action: dismiss)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .focused($focus, equals: .back)
                    Text(L("Now Playing"))
                        .font(MediaTheme.font(.pageTitle, .semibold))
                        .foregroundStyle(MediaTheme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, MediaTheme.pageMargin)
                .padding(.top, MediaTheme.railSpacing)

                if let model = playback.model {
                    MusicNowPlayingContentView(
                        model: model,
                        playback: playback,
                        focus: $focus,
                        openQueue: openQueue,
                        retry: retry,
                        openSpeedChooser: openSpeedChooser,
                        openSleepTimerChooser: openSleepTimerChooser
                    )
                } else {
                    MusicNowPlayingStateView(
                        state: state,
                        focus: $focus,
                        retry: retry,
                        message: playback.failureMessage
                    )
                }
            }
            if let chooser {
                ChooserPanel(chooser: chooser, done: closeChooser)
            }
        }
        .foregroundStyle(MediaTheme.textPrimary)
    }

    private var roadmapContent: some View {
        ZStack {
            MusicRoadmapBackground(item: backgroundItem)
            if let model = playback.model {
                MusicNowPlayingContentView(
                    model: model,
                    playback: playback,
                    focus: $focus,
                    openQueue: openQueue,
                    retry: retry,
                    openSpeedChooser: openSpeedChooser,
                    openSleepTimerChooser: openSleepTimerChooser
                )
            } else {
                MusicRoadmapStateView(
                    state: state,
                    focus: $focus,
                    retry: retry,
                    message: playback.failureMessage
                )
            }
            VStack {
                HStack {
                    Spacer()
                    CircleGlassButton(
                        label: L("Back"),
                        systemImage: "chevron.backward",
                        size: 68,
                        action: dismiss
                    )
                    .focused($focus, equals: .back)
                }
                Spacer()
            }
            .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
            .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .fullScreenCover(item: $chooser, onDismiss: { focus = focusAfterChooser }) { current in
            MusicChooserPanel(chooser: current, done: closeChooser)
        }
    }

    private var backgroundItem: Item {
        playback.model?.request.item ?? playback.pendingItem ?? initialRequest.item
    }

    private var state: MusicNowPlayingStateView.State {
        switch playback.phase {
        case .failed: return .failed
        case .loading: return .loading
        default: return .empty
        }
    }

    private func start() async {
        playback.setFullScreenPresented(true)
        let transition = YouTubeMusicPlaybackSessionPolicy.presentation(
            requestIsMusic: true,
            requestID: initialRequest.id,
            activeRequestID: playback.model?.request.id
        )
        if transition == .startNewSession {
            _ = await playback.start(initialRequest, session: session, prefs: prefs)
        }
        restoreFocusIfNeeded()
    }

    private func restoreFocusIfNeeded() {
        let shouldRestore = YouTubeMusicPlaybackSessionPolicy.shouldRestoreNowPlayingFocus(
            isInitialFocusPending: needsInitialFocus,
            focusIsMissing: focus == nil,
            isChooserPresented: chooser != nil
        )
        if chooser != nil {
            needsInitialFocus = false
        }
        guard shouldRestore else { return }
        needsInitialFocus = false
        restoreFocus()
    }

    private func restoreFocus() {
        if playback.model?.failure != nil ||
            (playback.failureMessage != nil && playback.failureKind != .next) {
            focus = .retry
        } else if playback.model != nil {
            focus = .play
        } else {
            focus = .back
        }
    }

    private func openSpeedChooser() {
        needsInitialFocus = false
        focusAfterChooser = .speed
        let rates = YouTubeLocalSettings.supportedMusicPlaybackRates
        let current = playback.model?.speed ?? prefs.youtubeMusicPlaybackRate
        chooser = Chooser(
            title: L("Playback speed"),
            options: rates.map { (musicPlaybackRateLabel($0), String($0)) },
            current: String(current)
        ) { value in
            guard let rate = Double(value) else { return }
            playback.selectPlaybackRate(rate)
        }
    }

    private func openSleepTimerChooser() {
        needsInitialFocus = false
        focusAfterChooser = .sleepTimer
        let options = [(L("Off"), "off")] + YouTubeMusicSleepTimerPolicy.allowedMinutes.map {
            (musicSleepMinutesLabel($0), String($0))
        }
        chooser = Chooser(
            title: L("Sleep timer"),
            options: options,
            current: playback.sleepTimerMinutes.map(String.init) ?? "off"
        ) { value in
            playback.startSleepTimer(minutes: value == "off" ? nil : Int(value))
        }
    }

    private func closeChooser() {
        chooser = nil
        focus = focusAfterChooser
    }

    private func dismiss() {
        close()
    }

    private func retry() {
        Task { await playback.retry(session: session, prefs: prefs) }
    }

    private var playPauseAction: (() -> Void)? {
        guard YouTubeMusicPlaybackSessionPolicy.shouldHandlePlayPauseLocally(
            engineOwnsAudioNowPlaying: playback.model?.engine.ownsAudioNowPlaying ?? false
        ) else { return nil }
        return togglePlayback
    }

    private func togglePlayback() {
        if playback.model?.failure != nil {
            Task { await playback.retry(session: session, prefs: prefs) }
        } else if playback.phase == .ended {
            Task { await playback.replay(session: session, prefs: prefs) }
        } else {
            playback.togglePause()
        }
    }
}
