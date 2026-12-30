import EnglobeDCore
import StremioKit
import SwiftUI

// The web app's title page (pages/item.tsx) as a TV shows it: the backdrop over the top,
// the poster beside the title's logo, facts, genres and overview, its actions, then the
// seasons as pills over a row of episodes, the cast, and titles like it.

struct DetailView: View {
    @Environment(Session.self) var session
    @Environment(Preferences.self) var prefs
    @Environment(MusicPlaybackSession.self) var musicPlayback
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let item: Item
    /// The trailer playing, or being found.
    @State var trailer: PlayRequest?
    @State var findingTrailer = false
    @State var trailerFailed = false

    @State var full: Item?
    /// Méta Stremio déjà chargée — réutilisée pour saisons / refresh local (pas de re-fetch).
    @State var meta: StremioMeta?
    @State var seasons: [Item] = []
    @State var season: Item?
    @State var episodes: [Item] = []
    @State var nextUp: Item?
    @State var similar: [Item] = []
    @State var choice: VersionChoice?
    @State var loading = false
    @State var loadError: String?
    /// Garde d’écriture : un `load` périmé ne peut pas écraser un plus récent.
    @State var loadGeneration = 0
    /// Épisodes TMDB par numéro de saison (vidés quand `item.id` change).
    @State var seasonTMDBByNumber: [Int: [TMDBEpisodeDisplay]] = [:]
    @Bindable var reachability = NetworkReachability.shared
    /// Episode card to focus after returning from playback — le `@FocusState` vit dans `EpisodeRail`.
    @State var pendingEpisodeFocus: String?
    @Namespace var detailScope
    /// Anti double-ouverture player.
    @State var lastPlayAt: TimeInterval?
    /// Anti double-déclenchement menu saison.
    @State var lastSeasonMarkAt: TimeInterval?
    /// Progression par `Item.id` de saison (hors `userData`).
    @State var seasonProgressById: [String: SeasonProgress] = [:]
    /// Rechargement soft après retour réseau — annulé avec la fiche.
    @State var reconnectTask: Task<Void, Never>?
    @State var trailerTask: Task<Void, Never>?

    var shown: Item { full ?? item }

    /// Titre ou poster déjà présents sur `item` → en-tête immédiat sans attendre la méta.
    var hasHeaderSeed: Bool {
        let named = !(item.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return named || ArtURL.poster(item) != nil
    }

    var detailPhase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: full != nil || (hasHeaderSeed && loadError == nil),
            isLoading: loading && full == nil && !hasHeaderSeed,
            error: loadError
        )
    }

    /// Cible Lecture : nextUp, sinon revoir (1er épisode régulier / film), jamais le calcul Accueil.
    var target: Item? {
        if shown.isSeries {
            if let nextUp { return nextUp }
            if seriesIsFullyWatched, let first = rewatchEpisode { return first }
            return nil
        }
        return shown.playable ? shown : nil
    }

    /// Aligné sur `applyLibraryUserData` (bitfield complète → `played`).
    var seriesIsFullyWatched: Bool {
        shown.isSeries && (shown.userData?.played == true)
    }

    var rewatchEpisode: Item? {
        guard let meta else { return nil }
        return StremioLibraryBridge.firstRegularEpisode(from: meta)
    }

    var upcomingEpisode: Item? {
        guard shown.isSeries, nextUp == nil, !seriesIsFullyWatched, let meta else { return nil }
        let lib = session.services.library.item(
            matching: meta.libraryLookupIDs + [item.stremioID, meta.id],
            nameHint: meta.name
        )
        return StremioLibraryBridge.nextUnairedEpisode(from: meta, library: lib)
    }

    var playInfo: PlayButtonInfo {
        let playable = target
        let runtimeMs = playable?.runTimeTicks.map { Double($0) / 10_000 }
            ?? shown.runTimeTicks.map { Double($0) / 10_000 }
        let upcoming = playable == nil ? upcomingEpisode : nil
        let finishedSeries = seriesIsFullyWatched
        return PlayButtonInfoBuilder.make(
            isSeries: shown.isSeries,
            episodeCode: shown.isSeries ? playable?.episodeCode : nil,
            episodeTitle: shown.isSeries ? playable?.name : nil,
            resumeMs: finishedSeries ? nil : playable?.resumeMs,
            runtimeMs: runtimeMs,
            playedPercentage: finishedSeries ? nil : playable?.userData?.playedPercentage,
            isFullyWatched: shown.isSeries ? finishedSeries : (shown.userData?.played == true),
            // Cible déjà choisie (nextUp / rewatch) → bouton ; sinon éventuelle ligne « à venir ».
            isReleased: playable != nil || upcoming == nil,
            upcomingCode: upcoming?.episodeCode,
            upcomingAirDate: upcoming.flatMap { StremioLibraryBridge.airDate($0) },
            // `target` a déjà résolu le 1er épisode régulier si série terminée — pas de 2ᵉ scan.
            firstRegularEpisodeCode: finishedSeries ? playable?.episodeCode : nil
        )
    }

    private var presentationPhase: ContentPhase {
        ContentPresentationResolver.resolve(
            basePhase: detailPhase,
            isOffline: !reachability.isOnline,
            hasContentForOfflinePresentation: full != nil || hasHeaderSeed
        )
    }

    func openPlayback(_ item: Item, startMs: Double?) {
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: now)
        guard gate.accepted else { return }
        lastPlayAt = gate.nextStamp
        choice = VersionChoice(item: item, startMs: startMs)
    }

    var body: some View {
        EnglobedContentStateView(
            phase: presentationPhase,
            hasCachedContent: full != nil || hasHeaderSeed,
            emptyMessage: L("This title couldn't be found."),
            emptyActionTitle: L("Try again"),
            emptyAction: { Task { await load(forcePull: true) } },
            errorMessage: loadError ?? L("This title couldn't be found."),
            offlineMessage: L("You're offline. Check the network and try again."),
            retryTitle: L("Try again"),
            onRetry: { Task { await load(forcePull: true) } },
            skeleton: {
                VStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                    EnglobedSkeletonView(style: .hero)
                    RefonteSkeletonGrid(
                        count: 4,
                        shape: .video169,
                        width: EnglobedDesign.gridWidth4
                    )
                }
            },
            content: { detailScroll }
        )
        .focusScope(detailScope)
        // Soft pull : cache library local d’abord ; pas de force cloud à chaque push Navigation.
        .task(id: item.id) {
            trailerTask?.cancel()
            trailerTask = nil
            seasonTMDBByNumber = [:]
            seasonProgressById = [:]
            meta = nil
            if let current = full, current.id != item.id, current.stremioID != item.stremioID {
                full = nil
                seasons = []
                episodes = []
                nextUp = nil
                similar = []
                loadError = nil
            }
            await load(forcePull: false)
        }
        // Vu / favori / fin de lecture : refresh local uniquement (pas de re-fetch méta/TMDB).
        .reloadOnWatchChange { refreshUserData() }
        .playFlow($choice) { refreshUserData() }
        .fullScreenCover(item: $trailer) { request in
            PlayerScreen(request: request, close: { trailer = nil })
                .environment(session)
                .environment(prefs)
        }
        .alert(L("This trailer didn't load."), isPresented: $trailerFailed) {
            Button(L("OK"), role: .cancel) {}
        }
        .onChange(of: reachability.isOnline) { wasOnline, online in
            guard online, !wasOnline else { return }
            reconnectTask?.cancel()
            reconnectTask = Task { await load(forcePull: false) }
        }
        .onDisappear {
            reconnectTask?.cancel()
            reconnectTask = nil
            trailerTask?.cancel()
            trailerTask = nil
        }
        // Background from artwork: this title's.
        .washed(by: shown)
    }

    var detailScroll: some View {
        ScrollViewReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: EnglobedDesign.space80) {
                    header
                    if shown.isSeries {
                        if seasons.isEmpty && full == nil {
                            detailBlockSkeleton(height: 420)
                        } else {
                            seasonsSection { _ in
                                page.scrollTo("seasons", anchor: .top)
                            }
                            .id("seasons")
                        }
                    }
                    if (shown.people ?? []).isEmpty, full == nil {
                        detailBlockSkeleton(height: 360)
                    } else {
                        castSection
                    }
                    if !similar.isEmpty {
                        ItemRow(
                            row: HomeRow(id: "similar", title: L("More like this"), items: similar),
                            titleSpacing: EnglobedDesign.space32,
                            verticalPadding: EnglobedDesign.space8,
                            cardSpacing: EnglobedDesign.space48
                        )
                    }
                    if shown.isMovie {
                        informationSection
                    }
                }
                .padding(.bottom, EnglobedDesign.space24)
            }
            .edgeToEdge()
            .onChange(of: pendingEpisodeFocus) { _, id in
                guard id != nil else { return }
                page.scrollTo("seasons", anchor: .top)
            }
        }
    }

    func detailBlockSkeleton(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: EnglobedDesign.thumbnailRadius, style: .continuous)
            .fill(EnglobedDesign.skeletonSurface)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .accessibilityHidden(true)
    }

}
