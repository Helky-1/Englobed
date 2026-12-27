import SwiftUI

struct MusicNowPlayingContentView: View {
    @Bindable var model: PlayerModel
    let playback: MusicPlaybackSession
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let openQueue: (() -> Void)?
    let retry: () -> Void
    let openSpeedChooser: () -> Void
    let openSleepTimerChooser: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Preferences.self) private var prefs

    var body: some View {
        VStack(spacing: MediaTheme.contentSpacing) {
            if let message = displayedFailure {
                HStack(alignment: .center, spacing: MediaTheme.contentSpacing) {
                    Text(message)
                        .font(MediaTheme.font(.body))
                        .foregroundStyle(MediaTheme.error)
                        .frame(maxWidth: 720, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(L("Retry"), action: retry)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .focused(focus, equals: .retry)
                }
                .padding(MediaTheme.contentSpacing)
                .background(
                    MediaTheme.surface,
                    in: .rect(cornerRadius: MediaTheme.cardCornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: MediaTheme.cardCornerRadius, style: .continuous)
                        .stroke(MediaTheme.border, lineWidth: 1)
                }
            }
            if playback.phase == .ended {
                Text(L("Playback finished."))
                    .font(MediaTheme.font(.body, .medium))
                    .foregroundStyle(MediaTheme.textSecondary)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: MediaTheme.sectionSpacing) {
                            MusicNowPlayingArtworkView(item: model.request.item)
                            MusicNowPlayingLyricsView(
                                model: model,
                                scrollToLine: { scrollToLine($0, proxy: proxy) }
                            )
                        }
                        VStack(alignment: .leading, spacing: MediaTheme.railSpacing) {
                            MusicNowPlayingArtworkView(item: model.request.item, compact: true)
                            MusicNowPlayingLyricsView(
                                model: model,
                                scrollToLine: { scrollToLine($0, proxy: proxy) }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if prefs.youtubeMusicLegacyNowPlaying {
                MusicNowPlayingControlsView(
                    model: model,
                    playback: playback,
                    focus: focus,
                    openQueue: openQueue,
                    openSpeedChooser: openSpeedChooser,
                    openSleepTimerChooser: openSleepTimerChooser
                )
            } else {
                MusicNowPlayingTransportView(
                    model: model,
                    playback: playback,
                    focus: focus,
                    openQueue: openQueue
                )
            }
        }
        .padding(.horizontal, MediaTheme.pageMargin)
        .padding(.bottom, MediaTheme.railSpacing)
    }

    private var displayedFailure: String? {
        if model.failure != nil { return L("This YouTube video didn't play.") }
        return playback.failureMessage
    }

    private func scrollToLine(_ id: String, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(Motion.ease(Motion.base)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }
}
