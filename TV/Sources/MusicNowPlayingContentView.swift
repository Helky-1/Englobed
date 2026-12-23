import SwiftUI

struct MusicNowPlayingContentView: View {
    @Bindable var model: PlayerModel
    let playback: MusicPlaybackSession
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let openQueue: (() -> Void)?
    let retry: () -> Void
    let openSpeedChooser: () -> Void
    let openSleepTimerChooser: () -> Void

    var body: some View {
        VStack(spacing: Theme.px(24)) {
            if let message = displayedFailure {
                HStack(spacing: Theme.px(16)) {
                    Text(message)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(2)
                    Button(L("Retry"), action: retry)
                        .buttonStyle(SoftPillStyle())
                        .focused(focus, equals: .retry)
                }
                .padding(.horizontal, Theme.px(20))
                .padding(.vertical, Theme.px(12))
                .background(Color.black.opacity(0.72), in: .rect(cornerRadius: Theme.px(12)))
            }
            if playback.phase == .ended {
                Text(L("Playback finished."))
                    .font(Theme.font(Theme.base, .medium))
                    .foregroundStyle(Theme.gray300)
            }
            HStack(alignment: .center, spacing: Theme.px(48)) {
                MusicNowPlayingArtworkView(item: model.request.item)
                MusicNowPlayingLyricsView(model: model)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            MusicNowPlayingControlsView(
                model: model,
                playback: playback,
                focus: focus,
                openQueue: openQueue,
                openSpeedChooser: openSpeedChooser,
                openSleepTimerChooser: openSleepTimerChooser
            )
        }
        .padding(.horizontal, Theme.px(48))
        .padding(.bottom, Theme.px(32))
    }

    private var displayedFailure: String? {
        if model.failure != nil { return L("This YouTube video didn't play.") }
        return playback.failureMessage
    }
}
