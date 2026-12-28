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
        if prefs.youtubeMusicLegacyNowPlaying {
            legacyContent
        } else {
            roadmapContent
        }
    }

    private var legacyContent: some View {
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
            MusicNowPlayingControlsView(
                model: model,
                playback: playback,
                focus: focus,
                openQueue: openQueue,
                openSpeedChooser: openSpeedChooser,
                openSleepTimerChooser: openSleepTimerChooser
            )
        }
        .padding(.horizontal, MediaTheme.pageMargin)
        .padding(.bottom, MediaTheme.railSpacing)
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
