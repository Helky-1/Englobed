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
        VStack(spacing: MediaTheme.contentSpacing) {
            ProgressTrack(
                clock: model.clock,
                scrub: model.scrubState,
                chapters: model.chapters,
                focused: false
            )
            .accessibilityLabel(Text(L("Playback")))
            PlaybackTimeLabel(
                clock: model.clock,
                scrub: model.scrubState,
                showTimeLeft: prefs.showTimeLeft
            )
            HStack(spacing: MediaTheme.cardSpacing) {
                if playback.previousItem != nil {
                    Button(L("Previous"), systemImage: "backward.end.fill", action: previous)
                        .labelStyle(.iconOnly)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .accessibilityLabel(Text(L("Previous")))
                        .focused(focus, equals: .previous)
                }
                Button(playLabel, systemImage: playIcon, action: togglePlayback)
                    .labelStyle(.iconOnly)
                    .buttonStyle(MediaButtonStyle(kind: .primary))
                    .accessibilityLabel(Text(playLabel))
                    .focused(focus, equals: .play)
                if playback.nextItem != nil {
                    Button(L("Next"), systemImage: "forward.end.fill", action: next)
                        .labelStyle(.iconOnly)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .accessibilityLabel(Text(L("Next")))
                        .focused(focus, equals: .next)
                }
                if let openQueue {
                    Button(L("Queue"), systemImage: "list.bullets", action: openQueue)
                        .labelStyle(.iconOnly)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .accessibilityLabel(Text(L("Queue")))
                        .focused(focus, equals: .queue)
                }
                Button(L("Playback options"), systemImage: "ellipsis.circle", action: { showsOptions = true })
                    .labelStyle(.iconOnly)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .accessibilityLabel(Text(L("Playback options")))
                    .focused(focus, equals: .options)
            }
            .frame(minHeight: 96)
            .focusSection()
        }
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
