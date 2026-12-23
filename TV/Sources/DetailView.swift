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
    @FocusState var playFocused: Bool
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

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Backdrop immédiat depuis `item` (continuité ArtWash carte → fiche).
            ItemBackdrop(item: shown, overArtwork: prefs.flag("artBackground", false))
            switch detailPhase {
            case .loading:
                ContentSkeletonGrid(count: 4, style: .wide)
                    .padding(.top, Theme.px(187))
                    .transition(.opacity)
            case .error, .offline:
                ContentStateView(
                    phase: detailPhase,
                    errorMessage: loadError ?? L("This title couldn't be found."),
                    onRetry: { Task { await load(forcePull: true) } }
                ) { EmptyView() }
                    .transition(.opacity)
            case .content, .empty:
                detailScroll
                    .transition(.opacity)
            }
        }
        .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: detailPhase)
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
        // Find versions when a title opens: what Play would play, looked for straight away.
        .task(id: target?.id) {
            guard prefs.flag("preloadVersions", false), let target, !target.isChannel else { return }
            VersionSearches.start(target.id)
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
        .onAppear {
            // Focus Lecture seulement quand le vrai bouton est là (pas la pilule squelette).
            if full != nil, !DetailArrival.focusNextEpisode { playFocused = true }
        }
        .onChange(of: full?.id) { _, _ in
            if full != nil, !DetailArrival.focusNextEpisode { playFocused = true }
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
                VStack(alignment: .leading, spacing: Theme.px(48)) {
                    header
                    if shown.isSeries {
                        if seasons.isEmpty && full == nil {
                            detailBlockSkeleton(height: Theme.px(200))
                                .pagePadding()
                                .heroReveal(delay: reduceMotion ? 0 : 0.08)
                        } else {
                            seasonsSection
                                .id("seasons")
                                .heroReveal(delay: reduceMotion ? 0 : 0.08)
                        }
                    }
                    if (shown.people ?? []).isEmpty, full == nil {
                        detailBlockSkeleton(height: Theme.px(140))
                            .pagePadding()
                            .heroReveal(delay: reduceMotion ? 0 : 0.12)
                    } else {
                        castSection
                            .heroReveal(delay: reduceMotion ? 0 : 0.12)
                    }
                    if !similar.isEmpty {
                        ItemRow(row: HomeRow(id: "similar", title: L("More like this"), items: similar))
                            .heroReveal(delay: reduceMotion ? 0 : 0.16)
                    }
                }
                // 26% down a 720-line screen.
                .padding(.top, Theme.px(187))
                .padding(.bottom, Theme.px(64))
            }
            .edgeToEdge()
            .onChange(of: pendingEpisodeFocus) { _, id in
                guard id != nil else { return }
                page.scrollTo("seasons", anchor: .top)
            }
        }
    }

    func detailBlockSkeleton(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
            .fill(Color.white.opacity(0.08))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .accessibilityHidden(true)
    }

}
