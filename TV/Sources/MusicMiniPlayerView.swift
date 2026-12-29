import SwiftUI

struct MusicMiniPlayerView: View {
    let playback: MusicPlaybackSession
    let focus: FocusState<Bool>.Binding
    let openQueue: () -> Void

    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @Environment(\.openMusicNowPlaying) private var openNowPlaying
    @FocusState private var controlFocus: MusicMiniPlayerFocus?

    var body: some View {
        if let model = playback.model {
            VStack(spacing: EnglobedDesign.space16) {
                if showsRetry, let message = playback.failureMessage {
                    ListRow(
                        title: message,
                        metadata: L("Retry"),
                        systemImage: "exclamationmark.triangle",
                        action: retry
                    )
                    .focused($controlFocus, equals: .retry)
                    .accessibilityLabel(Text(L("Retry")))
                }

                HStack(spacing: EnglobedDesign.space16) {
                    Button(action: openFullScreen) {
                        HStack(spacing: EnglobedDesign.space16) {
                            RefonteArtworkView(
                                url: ArtURL.still(model.request.item, height: 256),
                                systemImage: "music.note",
                                targetSize: CGSize(width: 72, height: 72)
                            )
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: EnglobedDesign.thumbnailRadius,
                                    style: .continuous
                                )
                            )

                            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                                Text(model.request.item.displayTitle)
                                    .font(EnglobedDesign.font(.body, .semibold))
                                    .lineLimit(1)
                                Text(model.request.item.seriesName ?? L("YouTube Music"))
                                    .font(EnglobedDesign.font(.caption1))
                                    .foregroundStyle(
                                        focus.wrappedValue
                                            ? EnglobedDesign.ink
                                            : EnglobedDesign.secondaryText
                                    )
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: 420, alignment: .leading)
                        }
                        .padding(EnglobedDesign.space8)
                    }
                    .buttonStyle(
                        RefonteCommandButtonStyle(
                            shape: .rounded(EnglobedDesign.thumbnailRadius),
                            appearance: .plain
                        )
                    )
                    .focused(focus)
                    .accessibilityLabel(Text(L("Open Now Playing")))
                    .accessibilityValue(Text(model.request.item.displayTitle))

                    CircleGlassButton(
                        label: L("Previous"),
                        systemImage: "backward.end.fill",
                        appearance: .plain,
                        size: 68,
                        isEnabled: playback.previousItem != nil,
                        action: previous
                    )
                    .focused($controlFocus, equals: .previous)
                    CircleGlassButton(
                        label: playLabel,
                        systemImage: playIcon,
                        appearance: .prominent,
                        size: 80,
                        action: togglePlayback
                    )
                    .focused($controlFocus, equals: .play)
                    CircleGlassButton(
                        label: L("Next"),
                        systemImage: "forward.end.fill",
                        appearance: .plain,
                        size: 68,
                        isEnabled: playback.nextItem != nil,
                        action: next
                    )
                    .focused($controlFocus, equals: .next)
                    CircleGlassButton(
                        label: L("Queue"),
                        systemImage: "list.bullet",
                        appearance: .plain,
                        size: 68,
                        action: openQueueFromMiniPlayer
                    )
                    .focused($controlFocus, equals: .queue)
                }
                .padding(.horizontal, EnglobedDesign.space16)
                .frame(height: 120)
                .frame(maxWidth: 1100)
                .background { Color.clear.englobedGlass(shape: Capsule()) }
                .glassEffectTransition(.materialize)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .focusSection()
            .onChange(of: showsRetry) { _, shows in
                guard !shows, controlFocus == .retry, playback.model != nil else { return }
                controlFocus = .play
            }
            .onChange(of: playback.previousItem?.musicSong?.queueEntryID) { _, id in
                restoreOpenFocusIfNeeded(id, control: .previous)
            }
            .onChange(of: playback.nextItem?.musicSong?.queueEntryID) { _, id in
                restoreOpenFocusIfNeeded(id, control: .next)
            }
            .onReceive(NotificationCenter.default.publisher(for: MusicQueueNavigation.didClose)) { notification in
                let origin = MusicQueueNavigation.origin(from: notification)
                if origin == .miniPlayer {
                    controlFocus = .queue
                } else if origin == .nowPlaying {
                    focus.wrappedValue = true
                }
            }
        }
    }

    private var showsRetry: Bool {
        (playback.failureKind == .next || playback.failureKind == .radio)
            && playback.failureMessage != nil
    }

    private var hasFailure: Bool {
        playback.model?.failure != nil
    }

    private var playLabel: String {
        if hasFailure { return L("Retry") }
        guard let model = playback.model else { return L("Play") }
        return model.paused || playback.phase == .ended ? L("Play") : L("Pause")
    }

    private var playIcon: String {
        if hasFailure { return "arrow.clockwise" }
        guard let model = playback.model else { return "play.fill" }
        return model.paused || playback.phase == .ended ? "play.fill" : "pause.fill"
    }

    private func openFullScreen() {
        openNowPlaying?()
    }

    private func restoreOpenFocusIfNeeded(_ id: String?, control: MusicMiniPlayerFocus) {
        guard id == nil, controlFocus == control else { return }
        controlFocus = nil
        focus.wrappedValue = true
    }

    private func openQueueFromMiniPlayer() {
        MusicQueueNavigation.postDidOpen(from: .miniPlayer)
        openQueue()
    }

    private func previous() {
        playback.previous(session: session, prefs: prefs)
    }

    private func next() {
        playback.next(session: session, prefs: prefs)
    }

    private func retry() {
        Task { await playback.retry(session: session, prefs: prefs) }
    }

    private func togglePlayback() {
        if hasFailure {
            Task { await playback.retry(session: session, prefs: prefs) }
        } else if playback.phase == .ended {
            Task { await playback.replay(session: session, prefs: prefs) }
        } else {
            playback.togglePause()
        }
    }
}
