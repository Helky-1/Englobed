import SwiftUI

struct MusicNowPlayingContentView: View {
    @Bindable var model: PlayerModel
    let playback: MusicPlaybackSession
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let openQueue: (() -> Void)?
    let retry: () -> Void
    let openSpeedChooser: () -> Void
    let openSleepTimerChooser: () -> Void

    @Environment(Preferences.self) private var prefs

    var body: some View {
        roadmapContent
    }

    private var roadmapContent: some View {
        ViewThatFits(in: .vertical) {
            roadmapLayout(compact: false)
            roadmapLayout(compact: true)
        }
        .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
        .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
    }

    @ViewBuilder
    private func roadmapLayout(compact: Bool) -> some View {
        VStack(spacing: EnglobedTheme.Design.space24) {
            if let message = displayedFailure {
                ListRow(
                    title: message,
                    systemImage: "exclamationmark.triangle",
                    action: retry
                )
                .focused(focus, equals: .retry)
                .frame(maxWidth: 800, alignment: .leading)
            }
            if playback.phase == .ended {
                Text(L("Playback finished."))
                    .font(EnglobedTheme.Design.font(.body, .medium))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
            }

            HStack(alignment: .center, spacing: EnglobedTheme.Design.space64) {
                if showsLyrics {
                    MusicRoadmapArtworkView(item: model.request.item, compact: compact)
                    MusicRoadmapLyricsView(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    Spacer(minLength: 0)
                    MusicRoadmapArtworkView(item: model.request.item, compact: compact)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            MusicPlaybackProgressView(
                clock: model.clock,
                scrub: model.scrubState,
                chapters: model.chapters,
                showTimeLeft: prefs.showTimeLeft
            )
            MusicNowPlayingTransportView(
                model: model,
                playback: playback,
                focus: focus,
                openQueue: openQueue
            )
        }
    }

    private var showsLyrics: Bool {
        model.isLoadingLyrics || !model.lyrics.isEmpty
    }

    private var displayedFailure: String? {
        if model.failure != nil { return L("This YouTube video didn't play.") }
        return playback.failureMessage
    }
}
