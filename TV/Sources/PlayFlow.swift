import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

/// How Play picks a version: as the settings say, by listing them, or by starting the first.
enum PlayMode {
    case usual, list, straight
}

/// Something to play: an item, from where it would start. A show plays its next episode.
struct VersionChoice: Identifiable {
    let id = UUID()
    let item: Item
    let startMs: Double?
    var mode: PlayMode = .usual
    /// File d’attente optionnelle (épisodes suivants).
    var queue: [Item] = []
    var youTubeQueueHistory: [Item] = []
    var rememberYouTubeRecent = false
    var recordYouTubeHistory = false
}

/// The version each title last played in, kept on this device, which resuming goes back to.
enum LastVersions {
    private static let limit = 500

    static func get(_ itemId: String) -> String? {
        Preferences.stringDictionary(.playbackLastVersions)[itemId]
    }

    static func set(_ itemId: String, _ source: MediaSource) {
        store(.playbackLastVersions, itemId, source.ownId)
        // Clé historique `playback.lastReleases` (inchangée) — fallback si l’id de version change.
        if let release = source.extra?.release { store(.playbackLastReleases, itemId, release) }
    }

    /// The version last played: by its id, else the one with its release when the version id drifted.
    static func find(_ itemId: String, in sources: [MediaSource]) -> MediaSource? {
        if let id = get(itemId), let same = sources.first(where: { $0.ownId == id }) { return same }
        guard let release = Preferences.stringDictionary(.playbackLastReleases)[itemId] else { return nil }
        return sources.first { $0.extra?.release == release }
    }

    private static func store(_ key: PrefKey, _ itemId: String, _ value: String) {
        var all = Preferences.stringDictionary(key)
        all[itemId] = value
        if all.count > limit, let evict = all.keys.first(where: { $0 != itemId }) {
            all.removeValue(forKey: evict)
        }
        Preferences.set(all, for: key)
    }
}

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
        return openQueueFromMusic
    }

    func body(content: Content) -> some View {
        content
            .environment(\.openMusicNowPlaying, openExistingMusic)
            .overlay(alignment: .bottom) {
                if let finding {
                    HStack(spacing: Theme.px(12)) {
                        ProgressView()
                        Text(findingStatusText(for: finding))
                            .font(Theme.font(Theme.base, .medium))
                    }
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(Color(white: 17 / 255).opacity(0.95), in: Capsule())
                    .padding(.bottom, Theme.px(40))
                    .transition(.opacity)
                } else if let playError {
                    HStack(spacing: Theme.px(16)) {
                        Text(playError.message)
                            .font(Theme.font(Theme.base, .medium))
                            .lineLimit(5)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: Theme.px(760), alignment: .leading)
                        if playError.retry != nil {
                            Button(L("Try again"), action: retryPlayback)
                                .buttonStyle(SoftPillStyle())
                        }
                    }
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(
                        Color(white: 17 / 255).opacity(0.95),
                        in: RoundedRectangle(cornerRadius: Theme.px(12))
                    )
                    .padding(.bottom, Theme.px(40))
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
                // The page stays in sight, dimmed, behind the panel.
                .presentationBackground(.clear)
                .musicMiniPlayerOverlay()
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
                .musicMiniPlayerOverlay()
            }
            .fullScreenCover(item: $youtubeCollection) { collection in
                YouTubeCollectionView(item: collection)
                    .environment(musicPlayback)
                    .musicMiniPlayerOverlay()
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
        playing = nil
        finished()
        openMusicQueue()
    }

    private func findingStatusText(for item: Item) -> String {
        if item.isYouTubeVideo {
            return L("Opening YouTube video…")
        }
        if item.isTwitchStream {
            return L("Ouverture du live Twitch…")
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
                showPlayError(TwitchItemBridge.lastPlayError ?? L("Ce live Twitch n’a pas pu démarrer."))
            }
            return
        }

        if choice.item.isChannel {
            if let request = await IPTVStore.shared.makePlayRequest(for: choice.item) {
                guard playGeneration == token, !Task.isCancelled else {
                    IPTVStore.shared.endPlayback()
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
    ) else { return VersionChoice(item: item, startMs: nil, mode: mode) }
    let lib = session.services.library.item(id: item.stremioID)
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

/// What the player is asked to play: an item, from a position, in a chosen version.
struct PlayRequest: Identifiable {
    let id = UUID()
    let item: Item
    var source: MediaSource
    let playSessionId: String?
    var startMs: Double?
    /// Trailer : ne met pas à jour la progression Stremio du titre.
    var isTrailer = false
    /// YouTube reste identifiable même quand un trailer garde l’item Stremio pour ses métadonnées.
    var youtubeVideoID: YouTubeVideoID? = nil
    /// Lecture YouTube Music : la file d’attente musicale alimente le « up next »
    /// (LiveStartupPlan garde loadExtras, sans IntroDB ni bibliothèque Stremio).
    var isMusicPlayback = false
    /// File d’attente optionnelle (épisodes suivants).
    var queue: [Item] = []
    var youTubeQueueHistory: [Item] = []
    var musicOriginalQueueIDs: [String]? = nil
    /// Audio languages in place of the account's, as a trailer's own language stands in for Original.
    var audioLanguages: [String]?
    /// Master HLS Twitch (pour Auto) et ladder de qualités.
    var twitchMasterURL: URL? = nil
    var twitchQualities: [TwitchStreamQuality] = []
    var twitchQualityID: String? = nil
    /// Usher / CDN officiel : pubs stitchées possibles → moniteur anti-pub.
    var twitchMayContainAds = false
    /// Media playlist sondé pour les marqueurs pub (variante concrète, pas le master Auto).
    var twitchAdMonitorURL: URL? = nil
    /// Mode VOD-delay : rester ~N secondes derrière le live edge (anti-pub).
    var twitchVodDelaySeconds: Double? = nil
    var rememberYouTubeRecent = false
    var recordYouTubeHistory = false
    var youtubeCaptionTracks: [YouTubeCaptionTrack] = []
    var youtubeChannelID: String?
    var youtubeChannelName: String?
    var youtubeQualityOptions: [YouTubeQualityOption] = []
    var youtubeSelectedQualityID: String? = nil
    var youtubeMaximumHeight: Int? = nil
    var youtubeClientName: String = ""
    var youtubeResolutionID: UUID? = nil
    var youtubeStreamKind: YouTubeStreamKind? = nil
    var youtubeUsesLocalManifest = false

    var resolvedYouTubeVideoID: YouTubeVideoID? { youtubeVideoID ?? item.youtubeVideoID }
    var isYouTubePlayback: Bool { resolvedYouTubeVideoID != nil }
    var usesYouTubeLocalActivity: Bool { rememberYouTubeRecent || recordYouTubeHistory }
}
