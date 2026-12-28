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
        ZStack {
            EnglobedTheme.Design.background
                .ignoresSafeArea()
            OptionsPanel(title: L("Playback options"), onDismiss: { dismiss() }) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        ListRow(
                            title: L("Shuffle"),
                            subtitle: playback.shuffleEnabled ? L("On") : L("Off"),
                            systemImage: "shuffle",
                            isSelected: playback.shuffleEnabled,
                            action: { Task { await playback.toggleShuffle() } }
                        )
                        .focused($focus, equals: .shuffle)

                        ListRow(
                            title: L("Repeat"),
                            subtitle: musicRepeatModeLabel(playback.repeatMode),
                            systemImage: repeatIcon,
                            isSelected: playback.repeatMode != .off,
                            action: { Task { await playback.cycleRepeat() } }
                        )
                        .focused($focus, equals: .repeatMode)
                        .accessibilityValue(Text(musicRepeatModeLabel(playback.repeatMode)))

                        ListRow(
                            title: L("Playback speed"),
                            metadata: musicPlaybackRateLabel(model.speed),
                            systemImage: "gauge.with.dots.needle.bottom.50percent",
                            showsChevron: true,
                            action: openSpeedChooser
                        )
                        .focused($focus, equals: .speed)
                        .accessibilityValue(Text(musicPlaybackRateLabel(model.speed)))

                        sleepTimerRow
                            .focused($focus, equals: .sleepTimer)
                    }
                }
                .scrollClipDisabled()
            }
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .navigationTitle(L("Playback options"))
        .defaultFocus($focus, .shuffle)
        .fullScreenCover(item: $chooser, onDismiss: { focus = focusAfterChooser }) { current in
            MusicChooserPanel(chooser: current, done: closeChooser)
        }
    }

    @ViewBuilder
    private var sleepTimerRow: some View {
        if playback.sleepTimerMinutes == nil {
            ListRow(
                title: L("Sleep timer"),
                subtitle: L("Off"),
                systemImage: "moon.zzz.fill",
                showsChevron: true,
                action: openSleepTimerChooser
            )
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                ListRow(
                    title: L("Sleep timer"),
                    subtitle: musicSleepTimerValue(
                        minutes: playback.sleepTimerMinutes,
                        remainingSeconds: playback.sleepTimerRemainingSeconds
                    ) ?? L("Sleep timer"),
                    systemImage: "moon.zzz.fill",
                    showsChevron: true,
                    action: openSleepTimerChooser
                )
                .monospacedDigit()
            }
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
