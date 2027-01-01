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
        VStack(spacing: EnglobedDesign.space24) {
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
                    .font(EnglobedDesign.font(.body, .medium))
                    .foregroundStyle(EnglobedDesign.secondaryText)
            }

            trackAndLyrics

            MusicPlaybackProgressView(
                clock: model.clock,
                scrub: model.scrubState,
                chapters: model.chapters,
                showTimeLeft: prefs.showTimeLeft
            )
            .frame(width: 1200)
            MusicNowPlayingTransportView(
                model: model,
                playback: playback,
                focus: focus,
                openQueue: openQueue
            )
        }
        .padding(.horizontal, EnglobedDesign.space64)
        .padding(.vertical, EnglobedDesign.space24)
    }

    @ViewBuilder
    private var trackAndLyrics: some View {
        if showsLyrics {
            HStack(alignment: .center, spacing: EnglobedDesign.space64) {
                MusicRoadmapArtworkView(item: model.request.item)
                MusicRoadmapLyricsView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            MusicRoadmapArtworkView(item: model.request.item, centersMetadata: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private var showsLyrics: Bool {
        guard model.musicLyricsEnabled else { return false }
        return model.isLoadingLyrics || !model.lyrics.isEmpty || model.lyricsLoadFinished
    }

    private var displayedFailure: String? {
        if model.failure != nil { return L("This YouTube video didn't play.") }
        return playback.failureMessage
    }
}
