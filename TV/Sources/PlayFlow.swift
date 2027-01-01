import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

private struct PlayFlowError: Identifiable {
    let id = UUID()
    let message: String
    let displayDuration: TimeInterval
    let retry: (() -> Void)?
}

/// Lists a choice's versions, or starts one straight away, then plays it over whatever screen asked.
/// As the web app's picker does: Play starts the first version when "Auto-play the first version" is on,
/// and resuming goes back to the version that was playing; otherwise Play lists them.
struct PlayFlow: ViewModifier {
    @Environment(Session.self) private var session
    @Environment(Preferences.self) private var prefs
    @Environment(ArtWash.self) private var wash
    @Environment(MusicPlaybackSession.self) private var musicPlayback
    @Binding var choice: VersionChoice?
    var finished: () -> Void = {}
    /// The one flow, the app's own, that opens the player again from Picture in Picture.
    var restoresPictureInPicture = false
    var openMusicQueue: (() -> Void)? = nil

    @State private var playing: PlayRequest?
    @State private var presentedRequestWasMusic = false
    @State private var restoreMiniFocusOnDismiss = false
    /// The model Picture in Picture hands back, for the player opened again on it.
    @State private var restored: PlayerModel?
    @ObservedObject private var pictureInPicture = TVPictureInPicture.shared
    /// Waits for the version sheet to close, as one screen can't open over another closing.
    @State private var pendingPlay: PlayRequest?
    /// The title a version is being found for, without the list.
    @State private var finding: Item?
    /// An episode the player played on to, whose versions are listed once the player has closed.
    @State private var listAfterPlayer: VersionChoice?
    @State private var youtubeCollectionAfterPlayer: YouTubeDiscoveryItem?
    @State private var youtubeCollection: YouTubeDiscoveryItem?
    /// Erreur IPTV / démarrage lecture (pas de fatalError silencieux).
    @State private var playError: PlayFlowError?
    @State private var playTask: Task<Void, Never>?
    @State private var playGeneration: UInt64 = 0

    private func straight(_ choice: VersionChoice) -> Bool {
        // A YouTube link has one resolved playback request, not a Stremio version sheet.
        if choice.item.isYouTubeVideo { return true }
        switch choice.mode {
        case .list: return false
        case .straight: return true
        case .usual:
            return prefs.autoPlayFirst || ((choice.startMs ?? 0) > 0 && LastVersions.get(choice.item.id) != nil)
        }
    }

    /// The list, for a choice that isn't played straight away.
    private var listed: Binding<VersionChoice?> {
        Binding(
            get: { choice.flatMap { straight($0) ? nil : $0 } },
            set: { choice = $0 }
        )
    }

    private var musicQueueAction: (() -> Void)? {
        guard openMusicQueue != nil else { return nil }
        return {
            MusicQueueNavigation.postDidOpen(from: .nowPlaying)
            openQueueFromMusic()
        }
    }

    func body(content: Content) -> some View {
        content
            .environment(\.openMusicNowPlaying, openExistingMusic)
            .overlay(alignment: .bottom) {
                if let finding {
                    PlayerDelayedContent(isLoading: true) {
                        HStack(spacing: EnglobedDesign.space16) {
                            ProgressView()
                                .tint(EnglobedDesign.accent)
                            Text(findingStatusText(for: finding))
                                .font(EnglobedDesign.font(.body, .medium))
                                .foregroundStyle(EnglobedDesign.primaryText)
                        }
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space16)
                        .background(EnglobedDesign.opaqueSurface, in: Capsule())
                    }
                    .transition(.opacity)
                } else if let playError {
                    HStack(spacing: EnglobedDesign.space24) {
                        Text(playError.message)
                            .font(EnglobedDesign.font(.body, .medium))
                            .foregroundStyle(EnglobedDesign.primaryText)
                            .lineLimit(5)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: 760, alignment: .leading)
                        if playError.retry != nil {
                            PlayerCapsuleButton(
                                label: L("Try again"),
                                prominent: true,
                                action: retryPlayback
                            )
                        }
                    }
                    .padding(EnglobedDesign.space24)
                    .background(EnglobedDesign.opaqueSurface, in: .rect(cornerRadius: EnglobedDesign.panelRadius))
                    .overlay {
                        RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius)
                            .stroke(EnglobedDesign.border, lineWidth: 1)
                    }
                    .transition(.opacity)
                    .task(id: playError.id) {
                        try? await Task.sleep(for: .seconds(playError.displayDuration))
                        guard !Task.isCancelled else { return }
                        self.playError = nil
                    }
                }
            }
            .onChange(of: pictureInPicture.restoring?.request.id) { _, _ in
                guard restoresPictureInPicture, let model = pictureInPicture.restoring, playing == nil else { return }
                restored = model
                playing = model.request
            }
            .onChange(of: choice?.id) { _, _ in
                guard let choice else { return }
                // Prefetch IntroDB dès le choix (avant ouverture du lecteur / collecte des streams).
                if prefs.introDB, !choice.item.isChannel, !choice.item.isStremioLive,
                   !choice.item.isTwitchStream, !choice.item.isYouTubeVideo {
                    IntroDB.prefetch(for: choice.item)
                }
                guard straight(choice) else { return }
                self.choice = nil
                playGeneration &+= 1
                let token = playGeneration
                playTask?.cancel()
                playTask = Task { await playStraight(choice, token: token) }
            }
            .fullScreenCover(item: listed, onDismiss: {
                if let request = pendingPlay {
                    pendingPlay = nil
                    present(request)
                }
            }) { choice in
                VersionsView(choice: choice) { request in
                    // A YouTube request has its own player item; keep the version
                    // attached to the Stremio title whose sheet produced it.
                    LastVersions.set(choice.item.id, request.source)
                    if prefs.introDB, !request.isYouTubePlayback {
                        IntroDB.prefetch(for: request.item)
                    }
                    pendingPlay = request
                    self.choice = nil
                }
                .environment(session)
                .environment(prefs)
                .environment(wash)
                .environment(musicPlayback)
                .musicMiniPlayerOverlay(openQueue: openQueueFromMusic)
            }
            .fullScreenCover(item: $playing, onDismiss: {
                restored = nil
                wash.animationsEnabled = true
                if presentedRequestWasMusic {
                    presentedRequestWasMusic = false
                    let originWasMiniPlayer = restoreMiniFocusOnDismiss
                    restoreMiniFocusOnDismiss = false
                    if YouTubeMusicPlaybackSessionPolicy.shouldRestoreMiniPlayerFocus(
                           hasActiveSession: musicPlayback.model != nil,
                           originWasMiniPlayer: originWasMiniPlayer
                       ) {
                        MusicNowPlayingNavigation.postDidClose()
                    }
                }
                if let collection = youtubeCollectionAfterPlayer {
                    youtubeCollectionAfterPlayer = nil
                    youtubeCollection = collection
                }
                if let next = listAfterPlayer {
                    listAfterPlayer = nil
                    choice = next
                }
            }) { request in
                Group {
                    if request.isMusicPlayback {
                        MusicNowPlayingView(
                            initialRequest: request,
                            close: {
                                playing = nil
                                finished()
                            },
                            openQueue: musicQueueAction
                        )
                    } else {
                        PlayerScreen(request: request, existing: restored?.request.id == request.id ? restored : nil, close: {
                            playing = nil
                            finished()
                        }, listVersions: { item in
                            listAfterPlayer = VersionChoice(item: item, startMs: item.userData?.played == true ? nil : item.resumeMs, mode: .list)
                        }, openYouTubeChannel: { collection in
                            youtubeCollectionAfterPlayer = .channel(collection)
                        })
                    }
                }
                .environment(session)
                .environment(prefs)
                .environment(musicPlayback)
                .musicMiniPlayerOverlay(openQueue: openQueueFromMusic)
            }
            .fullScreenCover(item: $youtubeCollection) { collection in
                YouTubeCollectionView(item: collection)
                    .environment(musicPlayback)
                    .musicMiniPlayerOverlay(openQueue: openQueueFromMusic)
            }
            .onChange(of: playing?.id) { _, id in
                // Pas d’animation de fond sous le player plein écran.
                wash.animationsEnabled = id == nil
            }
    }

    private func present(_ request: PlayRequest) {
        musicPlayback.prepare(for: request)
        presentedRequestWasMusic = request.isMusicPlayback
        restoreMiniFocusOnDismiss = false
        playing = request
    }

    private func openExistingMusic() {
        guard let model = musicPlayback.model else { return }
        restored = nil
        pendingPlay = nil
        choice = nil
        youtubeCollection = nil
        presentedRequestWasMusic = true
        restoreMiniFocusOnDismiss = true
        playing = model.request
    }

    private func openQueueFromMusic() {
        guard let openMusicQueue else { return }
        restoreMiniFocusOnDismiss = false
        pendingPlay = nil
        listAfterPlayer = nil
        youtubeCollectionAfterPlayer = nil
        choice = nil
        playing = nil
        youtubeCollection = nil
        finished()
        openMusicQueue()
    }

    private func findingStatusText(for item: Item) -> String {
        if item.isYouTubeVideo {
            return L("Opening YouTube video…")
        }
        if item.isTwitchStream {
            return L("Opening Twitch live stream…")
        }
        if item.isChannel || IPTVStore.shared.isChangingChannel {
            return L("Changing channel…")
        }
        return L(
            "Finding a version of %@…",
            item.isEpisode ? item.displayTitle : item.name ?? L("this")
        )
    }

    /// The version that was playing, else the first when auto-play / Play straight; else the list.
    @MainActor private func playStraight(_ choice: VersionChoice, token: UInt64) async {
        finding = choice.item
        defer {
            if playGeneration == token { finding = nil }
        }

        if choice.item.isYouTubeVideo {
            if var request = await YouTubeItemBridge.makePlayRequest(
                for: choice.item,
                startMs: choice.startMs,
                queue: choice.queue
            ) {
                guard playGeneration == token, !Task.isCancelled else { return }
                request.youTubeQueueHistory = choice.youTubeQueueHistory
                request.rememberYouTubeRecent = choice.rememberYouTubeRecent
                request.recordYouTubeHistory = choice.recordYouTubeHistory
                request.musicOriginalQueueIDs = choice.musicOriginalQueueIDs
                request.radio = choice.radio
                present(request)
            } else if playGeneration == token, !Task.isCancelled {
                showPlayError(
                    YouTubeItemBridge.lastPlayError ?? L("This YouTube video didn't play."),
                    displayDuration: 30,
                    retry: { self.choice = choice }
                )
            }
            return
        }

        if choice.item.isTwitchStream {
            if let request = await TwitchItemBridge.makePlayRequest(for: choice.item) {
                guard playGeneration == token, !Task.isCancelled else { return }
                present(request)
            } else if playGeneration == token {
                showPlayError(TwitchItemBridge.lastPlayError ?? L("This Twitch live stream could not start."))
            }
            return
        }

        if choice.item.isChannel {
            if let request = await IPTVStore.shared.makePlayRequest(for: choice.item) {
                guard playGeneration == token, !Task.isCancelled else {
                    IPTVStore.shared.endPlayback(owner: request.iptvPlaybackOwner)
                    return
                }
                present(request)
            } else if playGeneration == token {
                showPlayError(IPTVStore.shared.lastPlayError ?? L("This channel didn't play."))
            }
            return
        }

        // Stremio (addons) uniquement.
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        let type = choice.item.isEpisode ? "series" : choice.item.stremioType
        let id = choice.item.stremioID
        let options = await session.services.streams.collect(
            type: type, id: id, addons: session.services.installed
        ).filter(\.isPlayableOnTV).sortedForTriage()
        guard playGeneration == token, !Task.isCancelled else { return }
        let sources = options.map { $0.asMediaSource() }
        // Reprendre la dernière version si elle est encore là ; sinon première si auto-play / Play straight.
        let last = (choice.startMs ?? 0) > 0 ? LastVersions.find(choice.item.id, in: sources) : nil
        let source = last
            ?? ((prefs.autoPlayFirst || choice.mode == .straight) ? sources.first : nil)
        guard let source else {
            self.choice = VersionChoice(item: choice.item, startMs: choice.startMs, mode: .list)
            return
        }
        guard let option = options.first(where: { $0.id == source.ownId }) else {
            showPlayError(L("This version didn't play"))
            return
        }
        let request = await option.makePlayRequest(
            for: choice.item,
            startMs: choice.startMs,
            queue: choice.queue
        )
        guard playGeneration == token, !Task.isCancelled else { return }
        if let request {
            LastVersions.set(choice.item.id, request.source)
            present(request)
        } else if option.stream.hasYouTubeReference {
            showPlayError(
                YouTubeItemBridge.lastPlayError ?? L("This YouTube video didn't play."),
                displayDuration: 30,
                retry: { self.choice = choice }
            )
        } else {
            showPlayError(L("This version didn't play"))
        }
    }

    private func showPlayError(
        _ message: String,
        displayDuration: TimeInterval = 4,
        retry: (() -> Void)? = nil
    ) {
        playError = PlayFlowError(
            message: message,
            displayDuration: displayDuration,
            retry: retry
        )
    }

    private func retryPlayback() {
        let retry = playError?.retry
        playError = nil
        retry?()
    }

}

extension View {
    func playFlow(_ choice: Binding<VersionChoice?>, restoresPictureInPicture: Bool = false,
                  openMusicQueue: (() -> Void)? = nil,
                  finished: @escaping () -> Void = {}) -> some View {
        modifier(PlayFlow(
            choice: choice,
            finished: finished,
            restoresPictureInPicture: restoresPictureInPicture,
            openMusicQueue: openMusicQueue
        ))
    }
}

/// What playing a title means: a show's next episode, else the title from where it stopped.
@MainActor
func playChoice(
    for item: Item,
    session: Session,
    mode: PlayMode = .usual,
    requireReleased: Bool = true
) async -> VersionChoice? {
    guard item.isSeries else { return VersionChoice(item: item, startMs: item.resumeMs, mode: mode) }
    let addons = session.services.installed
    guard let meta = try? await session.services.metas.meta(
        type: "series", id: item.stremioID, addons: addons
    ) else { return nil }
    guard !Task.isCancelled else { return nil }
    // Crosswalk tt/tmdb/ancres (ST-011) : la ligne peut être stockée sous un alias
    // de `item.stremioID` — même résolution que DetailView+Library.refreshUserData.
    let lib = session.services.library.item(
        matching: meta.libraryLookupIDs + [item.stremioID, meta.id],
        nameHint: meta.name
    )
    guard let episode = StremioLibraryBridge.nextUpEpisode(
        from: meta,
        library: lib,
        requireReleased: requireReleased
    ) else { return nil }
    return VersionChoice(item: episode, startMs: episode.resumeMs, mode: mode)
}

/// Lets a page switch the rail's place.
private struct OpenPlaceKey: EnvironmentKey {
    static let defaultValue: (Place) -> Void = { _ in }
}

extension EnvironmentValues {
    var openPlace: (Place) -> Void {
        get { self[OpenPlaceKey.self] }
        set { self[OpenPlaceKey.self] = newValue }
    }
}
