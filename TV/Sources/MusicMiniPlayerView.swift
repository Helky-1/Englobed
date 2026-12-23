import SwiftUI

struct MusicMiniPlayerView: View {
    let playback: MusicPlaybackSession
    let focus: FocusState<Bool>.Binding

    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @Environment(\.openMusicNowPlaying) private var openNowPlaying
    @FocusState private var controlFocus: MusicMiniPlayerFocus?

    var body: some View {
        if let model = playback.model {
            VStack(spacing: Theme.px(8)) {
                if playback.failureKind == .next, let message = playback.failureMessage {
                    HStack(spacing: Theme.px(12)) {
                        Text(message)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(2)
                        Button(L("Retry"), action: retry)
                            .buttonStyle(SoftPillStyle())
                            .focused($controlFocus, equals: .retry)
                    }
                }

                HStack(spacing: Theme.px(16)) {
                    Button(action: openFullScreen) {
                        HStack(spacing: Theme.px(16)) {
                            CachedImage(
                                url: ArtURL.still(model.request.item, height: 128),
                                targetSize: CGSize(width: Theme.px(64), height: Theme.px(64))
                            ) { phase in
                                if case .success(let image) = phase {
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } else {
                                    ZStack {
                                        Theme.gray800
                                        Image(systemName: "music.note")
                                            .foregroundStyle(Theme.gray300)
                                    }
                                }
                            }
                            .frame(width: Theme.px(64), height: Theme.px(64))
                            .clipShape(.rect(cornerRadius: Theme.px(8)))
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: Theme.px(4)) {
                                Text(model.request.item.displayTitle)
                                    .font(Theme.font(Theme.base, .semibold))
                                    .lineLimit(1)
                                Text(model.request.item.seriesName ?? L("YouTube Music"))
                                    .font(Theme.font(Theme.sm))
                                    .foregroundStyle(Theme.gray300)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: Theme.px(520), alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .focused(focus)
                    .focusRing(focus.wrappedValue, radius: Theme.px(12))
                    .accessibilityLabel(Text(L("Open Now Playing")))
                    .accessibilityValue(Text(model.request.item.displayTitle))

                    Spacer(minLength: Theme.px(16))

                    if playback.previousItem != nil {
                        Button(L("Previous"), systemImage: "backward.end.fill", action: previous)
                            .labelStyle(.iconOnly)
                            .buttonStyle(ControlIconStyle(caption: L("Previous")))
                            .focused($controlFocus, equals: .previous)
                    }
                    Button(playLabel, systemImage: playIcon, action: togglePlayback)
                        .labelStyle(.iconOnly)
                        .buttonStyle(ControlIconStyle(caption: playLabel))
                        .focused($controlFocus, equals: .play)
                    if playback.nextItem != nil {
                        Button(L("Next"), systemImage: "forward.end.fill", action: next)
                            .labelStyle(.iconOnly)
                            .buttonStyle(ControlIconStyle(caption: L("Next")))
                            .focused($controlFocus, equals: .next)
                    }
                }
                .padding(.horizontal, Theme.px(20))
                .padding(.vertical, Theme.px(12))
                .background(Color(white: 17 / 255).opacity(0.97), in: .rect(cornerRadius: Theme.px(16)))
            }
            .padding(.horizontal, Theme.px(40))
            .padding(.bottom, Theme.px(20))
            .focusSection()
            .onChange(of: playback.previousItem?.musicSong?.queueEntryID) { _, id in
                restoreOpenFocusIfNeeded(id, control: .previous)
            }
            .onChange(of: playback.nextItem?.musicSong?.queueEntryID) { _, id in
                restoreOpenFocusIfNeeded(id, control: .next)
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
