import SwiftUI
import YouTubeMusicKit

struct MusicNowPlayingView: View {
    let initialRequest: PlayRequest
    let close: () -> Void
    let openQueue: (() -> Void)?

    @Environment(\.musicPlaybackSession) private var playback
    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @FocusState private var focus: MusicNowPlayingFocus?

    var body: some View {
        ZStack {
            MusicNowPlayingBackground(item: backgroundItem)
            VStack(spacing: Theme.px(20)) {
                HStack(spacing: Theme.px(20)) {
                    Button(L("Back"), systemImage: "chevron.backward", action: dismiss)
                        .buttonStyle(SoftPillStyle())
                        .focused($focus, equals: .back)
                    Text(L("Now Playing"))
                        .font(Theme.font(Theme.xl3, .bold))
                    Spacer()
                }
                .padding(.horizontal, Theme.px(48))
                .padding(.top, Theme.px(28))

                if let playback = playback {
                    if let model = playback.model {
                        MusicNowPlayingContentView(
                            model: model,
                            playback: playback,
                            focus: $focus,
                            openQueue: openQueue,
                            retry: retry
                        )
                    } else {
                        MusicNowPlayingStateView(
                            state: state(for: playback),
                            focus: $focus,
                            retry: retry,
                            message: playback.failureMessage
                        )
                    }
                } else {
                    MusicNowPlayingStateView(
                        state: .failed,
                        focus: $focus,
                        retry: retry,
                        message: L("The player couldn't start.")
                    )
                }
            }
        }
        .foregroundStyle(.white)
        .task(id: initialRequest.id) {
            await start()
        }
        .onDisappear {
            playback?.setFullScreenPresented(false)
        }
        .onChange(of: playback?.model?.request.id) { _, _ in
            restoreFocus()
        }
        .onChange(of: playback?.failureMessage) { _, _ in
            restoreFocus()
        }
        .onChange(of: playback?.model?.failure) { _, _ in
            restoreFocus()
        }
        .onChange(of: playback?.phase) { _, _ in
            restoreFocus()
        }
        .onExitCommand(perform: dismiss)
        .onPlayPauseCommand(perform: togglePlayback)
    }

    private var backgroundItem: Item {
        playback?.model?.request.item ?? playback?.pendingItem ?? initialRequest.item
    }

    private func state(for playback: MusicPlaybackSession) -> MusicNowPlayingStateView.State {
        switch playback.phase {
        case .failed: return .failed
        case .loading: return .loading
        default: return .empty
        }
    }

    private func start() async {
        guard let playback = playback else {
            focus = .retry
            return
        }
        playback.setFullScreenPresented(true)
        let transition = YouTubeMusicPlaybackSessionPolicy.presentation(
            requestIsMusic: true,
            requestID: initialRequest.id,
            activeRequestID: playback.model?.request.id
        )
        if transition == .startNewSession {
            _ = await playback.start(initialRequest, session: session, prefs: prefs)
        }
        restoreFocus()
    }

    private func restoreFocus() {
        guard let playback = playback else {
            focus = .retry
            return
        }
        if playback.failureMessage != nil || playback.model?.failure != nil {
            focus = .retry
        } else if playback.model != nil {
            focus = .play
        } else {
            focus = .back
        }
    }

    private func dismiss() {
        close()
    }

    private func retry() {
        guard let playback = playback else { return }
        Task { await playback.retry(session: session, prefs: prefs) }
    }

    private func togglePlayback() {
        guard let playback = playback else { return }
        if playback.model?.failure != nil {
            Task { await playback.retry(session: session, prefs: prefs) }
        } else if playback.phase == .ended {
            Task { await playback.replay(session: session, prefs: prefs) }
        } else {
            playback.togglePause()
        }
    }
}
