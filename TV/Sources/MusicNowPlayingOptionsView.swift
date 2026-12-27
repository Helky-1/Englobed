import SwiftUI
import YouTubeMusicKit

private enum MusicNowPlayingOptionsFocus: Hashable {
    case shuffle
    case repeatMode
    case speed
    case sleepTimer
}

struct MusicNowPlayingOptionsView: View {
    @Bindable var model: PlayerModel
    let playback: MusicPlaybackSession

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: MusicNowPlayingOptionsFocus?
    @State private var chooser: Chooser?
    @State private var focusAfterChooser: MusicNowPlayingOptionsFocus = .speed

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: MediaTheme.cardSpacing) {
                Text(L("Playback options"))
                    .font(MediaTheme.font(.pageTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)

                Button(L("Shuffle"), systemImage: "shuffle") {
                    Task { await playback.toggleShuffle() }
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: playback.shuffleEnabled)))
                .accessibilityValue(Text(playback.shuffleEnabled ? L("On") : L("Off")))
                .focused($focus, equals: .shuffle)

                Button(musicRepeatModeLabel(playback.repeatMode), systemImage: repeatIcon) {
                    Task { await playback.cycleRepeat() }
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: playback.repeatMode != .off)))
                .accessibilityLabel(Text(L("Repeat")))
                .accessibilityValue(Text(musicRepeatModeLabel(playback.repeatMode)))
                .focused($focus, equals: .repeatMode)

                Button(action: openSpeedChooser) {
                    Label(
                        musicPlaybackRateLabel(model.speed),
                        systemImage: "gauge.with.dots.needle.bottom.50percent"
                    )
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .accessibilityLabel(Text(L("Playback speed")))
                .accessibilityValue(Text(musicPlaybackRateLabel(model.speed)))
                .focused($focus, equals: .speed)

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
                .focused($focus, equals: .sleepTimer)
            }
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MediaTheme.pageMargin)
            .padding(.vertical, MediaTheme.railSpacing)
            .focusSection()
        }
        .background(MediaTheme.background.ignoresSafeArea())
        .foregroundStyle(MediaTheme.textPrimary)
        .navigationTitle(L("Playback options"))
        .defaultFocus($focus, .shuffle)
        .onExitCommand { dismiss() }
        .fullScreenCover(item: $chooser, onDismiss: { focus = focusAfterChooser }) { current in
            ChooserPanel(chooser: current, done: closeChooser)
        }
    }

    private var repeatIcon: String {
        playback.repeatMode == .one ? "repeat.1" : "repeat"
    }

    private func openSpeedChooser() {
        focusAfterChooser = .speed
        let rates = YouTubeLocalSettings.supportedMusicPlaybackRates
        chooser = Chooser(
            title: L("Playback speed"),
            options: rates.map { (musicPlaybackRateLabel($0), String($0)) },
            current: String(model.speed)
        ) { value in
            guard let rate = Double(value) else { return }
            playback.selectPlaybackRate(rate)
        }
    }

    private func openSleepTimerChooser() {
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
    }
}
