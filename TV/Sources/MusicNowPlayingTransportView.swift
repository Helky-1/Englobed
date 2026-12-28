import SwiftUI
import YouTubeMusicKit

struct MusicNowPlayingTransportView: View {
    @Bindable var model: PlayerModel
    let playback: MusicPlaybackSession
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let openQueue: (() -> Void)?

    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @State private var showsOptions = false

    var body: some View {
        ZStack {
            Color.clear.englobedGlass(shape: Capsule())
            HStack(spacing: 26) {
                CircleGlassButton(
                    label: L("Shuffle"),
                    systemImage: "shuffle",
                    appearance: .plain,
                    size: 68,
                    isSelected: playback.shuffleEnabled,
                    action: { Task { await playback.toggleShuffle() } }
                )
                .focused(focus, equals: .shuffle)
                .accessibilityValue(Text(playback.shuffleEnabled ? L("On") : L("Off")))

                if playback.previousItem != nil {
                    CircleGlassButton(
                        label: L("Previous"),
                        systemImage: "backward.end.fill",
                        appearance: .plain,
                        size: 68,
                        action: previous
                    )
                    .focused(focus, equals: .previous)
                }

                CircleGlassButton(
                    label: playLabel,
                    systemImage: playIcon,
                    appearance: .prominent,
                    size: 80,
                    action: togglePlayback
                )
                .focused(focus, equals: .play)

                if playback.nextItem != nil {
                    CircleGlassButton(
                        label: L("Next"),
                        systemImage: "forward.end.fill",
                        appearance: .plain,
                        size: 68,
                        action: next
                    )
                    .focused(focus, equals: .next)
                }

                if let openQueue {
                    CircleGlassButton(
                        label: L("Queue"),
                        systemImage: "list.bullets",
                        appearance: .plain,
                        size: 68,
                        action: openQueue
                    )
                    .focused(focus, equals: .queue)
                }

                CircleGlassButton(
                    label: L("Playback options"),
                    systemImage: "ellipsis.circle",
                    appearance: .plain,
                    size: 68,
                    action: { showsOptions = true }
                )
                .focused(focus, equals: .options)
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity)
        .focusSection()
        .fullScreenCover(isPresented: $showsOptions) {
            MusicNowPlayingOptionsView(model: model, playback: playback)
        }
        .onChange(of: playback.previousItem?.musicSong?.queueEntryID) { _, id in
            if id == nil, focus.wrappedValue == .previous {
                focus.wrappedValue = .play
            }
        }
        .onChange(of: playback.nextItem?.musicSong?.queueEntryID) { _, id in
            if id == nil, focus.wrappedValue == .next {
                focus.wrappedValue = .play
            }
        }
    }

    private var hasFailure: Bool {
        model.failure != nil
    }

    private var playLabel: String {
        if hasFailure { return L("Retry") }
        return model.paused || playback.phase == .ended ? L("Play") : L("Pause")
    }

    private var playIcon: String {
        if hasFailure { return "arrow.clockwise" }
        return model.paused || playback.phase == .ended ? "play.fill" : "pause.fill"
    }

    private func previous() {
        playback.previous(session: session, prefs: prefs)
    }

    private func next() {
        playback.next(session: session, prefs: prefs)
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
