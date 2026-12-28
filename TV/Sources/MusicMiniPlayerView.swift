import SwiftUI

struct MusicMiniPlayerView: View {
    let playback: MusicPlaybackSession
    let focus: FocusState<Bool>.Binding
    let openQueue: () -> Void

    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @Environment(\.openMusicNowPlaying) private var openNowPlaying
    @FocusState private var controlFocus: MusicMiniPlayerFocus?

    var body: some View {
        if let model = playback.model {
            VStack(spacing: MediaTheme.compactSpacing) {
                if playback.failureKind == .next || playback.failureKind == .radio,
                   let message = playback.failureMessage {
                    HStack(spacing: MediaTheme.contentSpacing) {
                        Text(message)
                            .font(MediaTheme.font(.metadata))
                            .foregroundStyle(MediaTheme.textSecondary)
                            .lineLimit(2)
                        Button(L("Retry"), action: retry)
                            .buttonStyle(MediaButtonStyle(kind: .secondary))
                            .focused($controlFocus, equals: .retry)
                    }
                    .padding(MediaTheme.contentSpacing)
                    .background(
                        MediaTheme.surface,
                        in: .rect(cornerRadius: MediaTheme.rowCornerRadius)
                    )
                }

                HStack(spacing: MediaTheme.contentSpacing) {
                    Button(action: openFullScreen) {
                        HStack(spacing: MediaTheme.contentSpacing) {
                            CachedImage(
                                url: ArtURL.still(model.request.item, height: 128),
                                targetSize: CGSize(
                                    width: MediaTheme.miniPlayerArtworkSize,
                                    height: MediaTheme.miniPlayerArtworkSize
                                )
                            ) { phase in
                                if case .success(let image) = phase {
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } else {
                                    ZStack {
                                        MediaTheme.surfaceElevated
                                        Image(systemName: "music.note")
                                            .font(MediaTheme.mediaSymbol(32))
                                            .foregroundStyle(MediaTheme.textSecondary)
                                    }
                                }
                            }
                            .frame(
                                width: MediaTheme.miniPlayerArtworkSize,
                                height: MediaTheme.miniPlayerArtworkSize
                            )
                            .clipShape(.rect(cornerRadius: MediaTheme.badgeCornerRadius))
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                                Text(model.request.item.displayTitle)
                                    .font(MediaTheme.font(.body, .semibold))
                                    .foregroundStyle(MediaTheme.textPrimary)
                                    .lineLimit(1)
                                Text(model.request.item.seriesName ?? L("YouTube Music"))
                                    .font(MediaTheme.font(.metadata))
                                    .foregroundStyle(MediaTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: 520, alignment: .leading)
                        }
                        .padding(MediaTheme.compactSpacing)
                    }
                    .buttonStyle(MediaRowStyle())
                    .focused(focus)
                    .accessibilityLabel(Text(L("Open Now Playing")))
                    .accessibilityValue(Text(model.request.item.displayTitle))

                    Spacer(minLength: MediaTheme.contentSpacing)

                    if playback.previousItem != nil {
                        Button(L("Previous"), systemImage: "backward.end.fill", action: previous)
                            .labelStyle(.iconOnly)
                            .buttonStyle(MediaButtonStyle(kind: .secondary))
                            .accessibilityLabel(Text(L("Previous")))
                            .focused($controlFocus, equals: .previous)
                    }
                    Button(playLabel, systemImage: playIcon, action: togglePlayback)
                        .labelStyle(.iconOnly)
                        .buttonStyle(MediaButtonStyle(kind: .primary))
                        .accessibilityLabel(Text(playLabel))
                        .focused($controlFocus, equals: .play)
                    if playback.nextItem != nil {
                        Button(L("Next"), systemImage: "forward.end.fill", action: next)
                            .labelStyle(.iconOnly)
                            .buttonStyle(MediaButtonStyle(kind: .secondary))
                            .accessibilityLabel(Text(L("Next")))
                            .focused($controlFocus, equals: .next)
                    }
                    Button(L("Queue"), systemImage: "list.bullets", action: openQueueFromMiniPlayer)
                        .labelStyle(.iconOnly)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .accessibilityLabel(Text(L("Queue")))
                        .focused($controlFocus, equals: .queue)
                }
                .padding(MediaTheme.contentSpacing)
                .background(
                    MediaTheme.surfaceElevated,
                    in: .rect(cornerRadius: MediaTheme.cardCornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: MediaTheme.cardCornerRadius, style: .continuous)
                        .stroke(MediaTheme.border, lineWidth: 1)
                }
            }
            .padding(.horizontal, MediaTheme.railSpacing)
            .padding(.bottom, MediaTheme.cardSpacing)
            .focusSection()
            .onChange(of: playback.previousItem?.musicSong?.queueEntryID) { _, id in
                restoreOpenFocusIfNeeded(id, control: .previous)
            }
            .onChange(of: playback.nextItem?.musicSong?.queueEntryID) { _, id in
                restoreOpenFocusIfNeeded(id, control: .next)
            }
            .onReceive(NotificationCenter.default.publisher(for: MusicQueueNavigation.didClose)) { notification in
                let origin = MusicQueueNavigation.origin(from: notification)
                if origin == .miniPlayer {
                    controlFocus = .queue
                } else if origin == .nowPlaying {
                    focus.wrappedValue = true
                }
            }
        }
    }

    private var hasFailure: Bool {
        playback.model?.failure != nil
    }

    private var playLabel: String {
        if hasFailure { return L("Retry") }
        guard let model = playback.model else { return L("Play") }
        return model.paused || playback.phase == .ended ? L("Play") : L("Pause")
    }

    private var playIcon: String {
        if hasFailure { return "arrow.clockwise" }
        guard let model = playback.model else { return "play.fill" }
        return model.paused || playback.phase == .ended ? "play.fill" : "pause.fill"
    }

    private func openFullScreen() {
        openNowPlaying?()
    }

    private func restoreOpenFocusIfNeeded(_ id: String?, control: MusicMiniPlayerFocus) {
        guard id == nil, controlFocus == control else { return }
        controlFocus = nil
        focus.wrappedValue = true
    }

    private func openQueueFromMiniPlayer() {
        MusicQueueNavigation.postDidOpen(from: .miniPlayer)
        openQueue()
    }

    private func previous() {
        playback.previous(session: session, prefs: prefs)
    }

    private func next() {
        playback.next(session: session, prefs: prefs)
    }

    private func retry() {
        Task { await playback.retry(session: session, prefs: prefs) }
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
