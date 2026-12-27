import SwiftUI
import YouTubeMusicKit

struct MusicNowPlayingControlsView: View {
    @Bindable var model: PlayerModel
    let playback: MusicPlaybackSession
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let openQueue: (() -> Void)?
    let openSpeedChooser: () -> Void
    let openSleepTimerChooser: () -> Void

    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs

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
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .focused(focus, equals: .queue)
                }
            }
            .frame(minHeight: 96)
            .focusSection()

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 280), spacing: MediaTheme.contentSpacing)],
                spacing: MediaTheme.contentSpacing
            ) {
                Button(L("Shuffle"), systemImage: "shuffle") {
                    Task { await playback.toggleShuffle() }
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: playback.shuffleEnabled)))
                .accessibilityValue(Text(playback.shuffleEnabled ? L("On") : L("Off")))
                .focused(focus, equals: .shuffle)

                Button(musicRepeatModeLabel(playback.repeatMode), systemImage: repeatIcon) {
                    Task { await playback.cycleRepeat() }
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: playback.repeatMode != .off)))
                .accessibilityLabel(Text(L("Repeat")))
                .accessibilityValue(Text(musicRepeatModeLabel(playback.repeatMode)))
                .focused(focus, equals: .repeatMode)

                Button(action: openSpeedChooser) {
                    Label(musicPlaybackRateLabel(model.speed), systemImage: "gauge.with.dots.needle.bottom.50percent")
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .accessibilityLabel(Text(L("Playback speed")))
                .accessibilityValue(Text(musicPlaybackRateLabel(model.speed)))
                .focused(focus, equals: .speed)

                Button(action: openSleepTimerChooser) {
                    HStack(spacing: MediaTheme.compactSpacing) {
                        Image(systemName: "moon.zzz.fill")
                        MusicSleepTimerLabel(
                            minutes: playback.sleepTimerMinutes,
                            remainingSeconds: { playback.sleepTimerRemainingSeconds }
                        )
                    }
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .accessibilityLabel(Text(L("Sleep timer")))
                .focused(focus, equals: .sleepTimer)
            }
            .focusSection()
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

    private var repeatIcon: String {
        playback.repeatMode == .one ? "repeat.1" : "repeat"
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
