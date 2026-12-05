import EnglobeDCore
import StremioKit
import SwiftUI

// The web app's title page (pages/item.tsx) as a TV shows it: the backdrop over the top,
// the poster beside the title's logo, facts, genres and overview, its actions, then the
// seasons as pills over a row of episodes, the cast, and titles like it.

struct DetailView: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: Item
    /// The trailer playing, or being found.
    @State private var trailer: PlayRequest?
    @State private var findingTrailer = false
    @State private var trailerFailed = false

    @State private var full: Item?
    @State private var seasons: [Item] = []
    @State private var season: Item?
    @State private var episodes: [Item] = []
    @State private var nextUp: Item?
    @State private var similar: [Item] = []
    @State private var choice: VersionChoice?
    @State private var loading = false
    @State private var loadError: String?
    @ObservedObject private var reachability = NetworkReachability.shared
    @FocusState private var playFocused: Bool
    /// Episode card to focus after returning from playback — le `@FocusState` vit dans `EpisodeRail`.
    @State private var pendingEpisodeFocus: String?
    @Namespace private var detailScope
    /// Anti double-ouverture player.
    @State private var lastPlayAt: TimeInterval?

    private var shown: Item { full ?? item }

    private var detailPhase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: full != nil,
            isLoading: loading && full == nil,
            error: loadError
        )
    }

    /// What Play plays: the title, or a show's next episode.
    private var target: Item? { shown.isSeries ? nextUp : (shown.playable ? shown : nil) }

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
                ScrollViewReader { page in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.px(48)) {
                            header
                            if shown.isSeries {
                                seasonsSection
                                    .id("seasons")
                                    .heroReveal(delay: reduceMotion ? 0 : 0.08)
                            }
                            castSection
                                .heroReveal(delay: reduceMotion ? 0 : 0.12)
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
                .transition(.opacity)
            }
        }
        .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: detailPhase)
        .focusScope(detailScope)
        // Soft pull : cache library local d’abord ; pas de force cloud à chaque push Navigation.
        .task(id: item.id) { await load(forcePull: false) }
        // Find versions when a title opens: what Play would play, looked for straight away.
        .task(id: target?.id) {
            guard prefs.flag("preloadVersions", false), let target, !target.isChannel else { return }
            VersionSearches.start(target.id)
        }
        // Soft reload : un pull forcé juste après mark peut reprendre un remote stale
        // et effacer la bitfield qu’on vient d’écrire (MobLand / doublons tt vs tmdb).
        .reloadOnWatchChange { await load(forcePull: false) }
        .playFlow($choice) { Task { await load(forcePull: false) } }
        .fullScreenCover(item: $trailer) { request in
            PlayerScreen(request: request, close: { trailer = nil })
                .environmentObject(session)
                .environmentObject(prefs)
        }
        .alert(L("This trailer didn't load."), isPresented: $trailerFailed) {
            Button(L("OK"), role: .cancel) {}
        }
        .onAppear {
            if !DetailArrival.focusNextEpisode { playFocused = true }
        }
        .onChange(of: full?.id) { _, _ in
            if !DetailArrival.focusNextEpisode { playFocused = true }
        }
        // Background from artwork: this title's.
        .washed(by: shown)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: Theme.px(32)) {
            RemoteImage(url: ArtURL.poster(shown, height: 672))
                .frame(width: Theme.px(224), height: Theme.px(336))
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous).stroke(.white.opacity(0.1), lineWidth: Theme.px(1)))
                .shadow(color: .black.opacity(0.6), radius: Theme.px(24), y: Theme.px(12))
                .heroReveal(delay: 0)
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                TitleLogo(item: shown, maxHeight: Theme.px(128), maxWidth: Theme.px(416), titleSize: 48)
                if let tagline = shown.taglines?.first, !tagline.isEmpty {
                    Text(tagline).font(Theme.font(Theme.base)).italic().foregroundStyle(Theme.gray300)
                }
                facts
                if let genres = shown.genres, !genres.isEmpty {
                    HStack(spacing: Theme.px(6)) {
                        ForEach(genres.prefix(6), id: \.self) { genre in
                            Text(DisplayGenre.label(genre))
                                .font(Theme.font(Theme.xs, .semibold))
                                .padding(.horizontal, Theme.px(10))
                                .padding(.vertical, Theme.px(3))
                                .background(Capsule().fill(.white.opacity(0.1)))
                                .overlay(Capsule().stroke(.white.opacity(0.15), lineWidth: Theme.px(1)))
                        }
                    }
                }
                if let overview = shown.overview, !overview.isEmpty {
                    Text(overview)
                        .font(Theme.font(Theme.base))
                        .lineSpacing(Theme.px(5))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(4)
                }
                actions
            }
            .frame(maxWidth: Theme.px(768), alignment: .leading)
            .heroReveal(delay: reduceMotion ? 0 : 0.05)
        }
        .pagePadding()
    }

    /// `2024 • PG-13 • 2h 47m • ★ 8.4`, the rating boxed.
    private var facts: some View {
        var chips: [MetaChip] = []
        if let year = shown.productionYear { chips.append(.text(String(year))) }
        if let rating = shown.officialRating, !rating.isEmpty {
            chips.append(.ratingBadge(rating))
        }
        if !shown.isSeries, let runtime = shown.runtimeText { chips.append(.text(runtime)) }
        if shown.isSeries, let status = shown.status, status == "Continuing" || status == "Ended" {
            chips.append(.text(status == "Ended" ? L("Ended") : L("Continuing")))
        }
        if let score = shown.communityRating, score > 0 {
            chips.append(.star(score))
        }
        return MetaLine(chips: chips)
            .font(Theme.font(Theme.sm))
            .foregroundStyle(Theme.gray200)
    }

    /// The web app's labels: `Resume S01E04`, `Resume from 1:35:11`, `Play S01E01`, `Play`.
    private var playLabel: String {
        let code = shown.isSeries ? target?.episodeCode : nil
        if let resume = target?.resumeMs {
            return code.map { L("Resume %@", "\($0)") } ?? L("Resume from %@", "\(clock(resume))")
        }
        return code.map { L("Play %@", "\($0)") } ?? L("Play")
    }

    private var actions: some View {
        HStack(spacing: Theme.px(8)) {
            if let target {
                Button {
                    let now = Date().timeIntervalSince1970
                    let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: now)
                    guard gate.accepted else { return }
                    lastPlayAt = gate.nextStamp
                    choice = VersionChoice(item: target, startMs: target.resumeMs)
                } label: {
                    Label(playLabel, systemImage: "play.fill")
                }
                .buttonStyle(PrimaryPillStyle())
                .focused($playFocused)
                .prefersDefaultFocus(true, in: detailScope)
                if target.resumeMs != nil {
                    Button {
                        choice = VersionChoice(item: target, startMs: 0)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(CircleIconStyle(caption: L("Restart")))
                    .accessibilityLabel(L("Restart"))
                }
            }
            if shown.remoteTrailers?.contains(where: { $0.url != nil }) == true {
                Button {
                    Task { await playTrailer() }
                } label: {
                    if findingTrailer { ProgressView() } else { Image(systemName: "film") }
                }
                .buttonStyle(CircleIconStyle(caption: L("Trailer")))
                .accessibilityLabel(L("Trailer"))
                .disabled(findingTrailer)
            }
            Button {
                Task { await setPlayed(!(shown.userData?.played ?? false)) }
            } label: {
                Image(systemName: "checkmark")
            }
            .buttonStyle(CircleIconStyle(
                active: shown.userData?.played == true,
                caption: L("Watched")
            ))
            .accessibilityLabel(L("Watched"))
            .iconBounce(trigger: shown.userData?.played == true)
            Button {
                Task { await setFavourite(!(shown.userData?.isFavorite ?? false)) }
            } label: {
                Image(systemName: shown.userData?.isFavorite == true ? "heart.fill" : "heart")
            }
            .buttonStyle(CircleIconStyle(
                active: shown.userData?.isFavorite == true,
                caption: L("Favorite")
            ))
            .accessibilityLabel(L("Favorite"))
            .iconBounce(trigger: shown.userData?.isFavorite == true)
        }
        .focusSection()
    }

    // MARK: Seasons and episodes

    private static let seasonPosterSize = CGSize(width: Theme.px(112), height: Theme.px(168))

    @ViewBuilder private var seasonsSection: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            if seasons.count > 1 {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: Theme.px(12)) {
                        // Identité stable = `Item.id` saison (jamais l’URL poster : mutable / partageable).
                        ForEach(seasons) { candidate in
                            SeasonPosterPicker(
                                candidate: candidate,
                                selected: candidate.id == season?.id,
                                size: Self.seasonPosterSize
                            ) {
                                season = candidate
                                Task { await loadEpisodes() }
                            }
                        }
                    }
                    .pagePadding()
                    .padding(.vertical, Theme.px(6))
                }
                .edgeToEdge()
                .focusSection()
            } else if let only = seasons.first {
                SeasonPosterPicker(
                    candidate: only,
                    selected: true,
                    size: Self.seasonPosterSize
                ) {
                    season = only
                    Task { await loadEpisodes() }
                }
                .pagePadding()
            }
            EpisodeRail(episodes: episodes, pendingFocus: $pendingEpisodeFocus) { episode in
                choice = VersionChoice(item: episode, startMs: episode.resumeMs)
            }
            .id(season?.id ?? "episodes")
            .transition(.opacity)
        }
        .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: season?.id)
    }

    // MARK: Cast

    @ViewBuilder private var castSection: some View {
        let cast = Array((shown.people ?? []).filter { $0.type == "Actor" || $0.type == nil }.prefix(30))
        if !cast.isEmpty {
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                Text(L("Cast")).font(Theme.font(Theme.xl, .semibold))
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                        ForEach(cast) { person in
                            PersonCard(person: person, url: personImage(person))
                        }
                    }
                    .pagePadding()
                    .padding(.vertical, Theme.px(8))
                }
                .edgeToEdge()
            }
            .focusSection()
        }
    }

    private func personImage(_ person: Person) -> URL? {
        nil
    }

    // MARK: Trailer

    /// Plays the title's first trailer: a YouTube one through the stream the app finds, as the web
    /// app's players do, any other by its address.
    private func playTrailer() async {
        guard !findingTrailer, let trailers = shown.remoteTrailers else { return }
        findingTrailer = true
        defer { findingTrailer = false }
        var found: (url: String, language: String?)?
        for candidate in trailers {
            if let id = candidate.youTubeId {
                let stream: YouTube.Stream? = await withCheckedContinuation { done in
                    YouTube.resolve(id) { done.resume(returning: $0) }
                }
                if let stream { found = (stream.url, stream.originalLanguage) }
            } else if let url = candidate.url, url.lowercased().hasPrefix("http") {
                found = (url, nil)
            }
            if found != nil { break }
        }
        guard let found else {
            trailerFailed = true
            return
        }
        // The account's audio languages, with Original meaning the trailer's own.
        let chosen = prefs.languages(list: "AudioLanguages", one: "AudioLanguagePreference")
        var languages = chosen.compactMap { $0 == "OriginalLanguage" ? found.language : $0 }
        if languages.isEmpty, let original = found.language { languages = [original] }
        trailer = PlayRequest(
            item: shown,
            source: MediaSource(id: "trailer", name: L("Trailer"), path: found.url),
            playSessionId: nil,
            startMs: nil,
            isTrailer: true,
            audioLanguages: languages
        )
    }

    // MARK: Loading

    private func load(forcePull: Bool = false) async {
        await loadStremio(forcePull: forcePull)
    }

    private func loadStremio(forcePull: Bool = false) async {
        let contentId = item.id
        if full == nil { loading = true }
        loadError = nil
        defer {
            if contentId == item.id { loading = false }
        }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard !Task.isCancelled, contentId == item.id else { return }
        let addons = session.services.installed
        guard !addons.isEmpty else {
            if full == nil {
                loadError = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            }
            return
        }
        // Soft par défaut (cache local) ; force uniquement si demandé explicitement.
        _ = try? await session.services.library.pull(force: forcePull)
        guard !Task.isCancelled, contentId == item.id else { return }
        let type = item.stremioType
        let id = item.stremioID
        guard let meta = try? await session.services.metas.meta(type: type, id: id, addons: addons) else {
            if full == nil {
                loadError = reachability.isOnline
                    ? L("This title couldn't be found.")
                    : L("You're offline. Check the network and try again.")
            }
            return
        }
        guard !Task.isCancelled, contentId == item.id else { return }

        // Passe 1 — first paint : meta + library, sans attendre TMDB / saisons FR.
        var painted = meta.asItem(tmdb: nil)
        let lib = session.services.library.item(
            matching: meta.libraryLookupIDs + [id],
            nameHint: meta.name
        )
        let episodeIDs = meta.sortedVideos.map(\.id)
        applyLibraryUserData(lib, to: &painted, episodeIDs: episodeIDs)
        full = painted
        similar = []

        let isSeries = meta.type.caseInsensitiveCompare("series") == .orderedSame
        if isSeries {
            // Structure + focus tout de suite ; posters après TMDB (1 seul paint final).
            paintSeriesShell(meta: meta, library: lib, seasonPosters: [:])
            await loadEpisodesStremio(meta: meta, library: lib, applyTMDB: false)
            guard !Task.isCancelled, contentId == item.id else { return }
            focusNextEpisodeIfNeeded()
        } else {
            seasons = []
            episodes = []
            nextUp = nil
            clearEpisodeFocusRequest()
        }

        // Passe 2 — enrichissement TMDB + posters saisons / titres FR (ne bloque pas Lecture).
        let tmdb = await session.services.tmdb.enrich(stremioID: meta.tmdbLookupID, type: type)
        guard !Task.isCancelled, contentId == item.id else { return }
        if tmdb == nil, let err = session.services.tmdb.lastError {
            AppLog.warn("tmdb", err)
        }
        var enriched = meta.asItem(tmdb: tmdb)
        applyLibraryUserData(lib, to: &enriched, episodeIDs: episodeIDs)
        full = enriched

        guard isSeries else { return }
        let stremioSeasons = Array(Set(meta.sortedVideos.compactMap(\.season))).sorted()
        let seriesFallback = tmdb?.posterURL
            ?? meta.poster.flatMap(URL.init(string:))
        let fetched = await session.services.tmdb.seasonPosters(stremioID: meta.tmdbLookupID)
        guard !Task.isCancelled, contentId == item.id else { return }
        AppLog.info(
            "tmdb",
            "posters: stremio=\(stremioSeasons) tmdbKeys=\(fetched.keys.sorted()) "
                + "fallback=\(seriesFallback?.lastPathComponent ?? "nil") "
                + "token=\(TMDBAuth.isConfigured ? "ok" : "missing")"
        )
        for number in stremioSeasons where fetched[number] == nil {
            AppLog.info("tmdb", "saison \(number): pas de clé TMDB → fallback série")
        }
        let paintedSeasonPosters = LiveTMDBService.displaySeasonPosters(
            tmdbPosters: fetched,
            stremioSeasonNumbers: stremioSeasons,
            seriesPoster: seriesFallback
        )
        if paintedSeasonPosters.isEmpty, let err = session.services.tmdb.lastError {
            AppLog.warn("tmdb", "posters saison: \(err)")
        }
        paintSeriesShell(meta: meta, library: lib, seasonPosters: paintedSeasonPosters)
        await loadEpisodesStremio(meta: meta, library: lib, applyTMDB: true)
    }

    private func applyLibraryUserData(
        _ lib: StremioKit.LibraryItem?,
        to item: inout Item,
        episodeIDs: [String] = []
    ) {
        guard let lib else { return }
        var data = item.userData ?? UserData()
        if item.isSeries {
            let fully = !episodeIDs.isEmpty
                && StremioLibraryBridge.isSeriesFullyWatched(library: lib, episodeIDs: episodeIDs)
            data.played = fully
            let left = StremioLibraryBridge.unplayedEpisodeCount(library: lib, episodeIDs: episodeIDs)
            data.unplayedItemCount = fully || left == 0 ? nil : left
            let mid = !fully && lib.state.duration > 0 && lib.state.timeOffset > 0 && !lib.state.isWatched
            data.playbackPositionTicks = mid ? Int64(lib.state.timeOffset) * 10_000 : nil
            data.playedPercentage = mid
                ? Double(lib.state.timeOffset) / Double(lib.state.duration) * 100
                : nil
        } else {
            data.played = lib.state.isWatched
            if lib.state.timeOffset > 0 {
                data.playbackPositionTicks = Int64(lib.state.timeOffset) * 10_000
            }
            if lib.state.duration > 0 {
                data.playedPercentage = Double(lib.state.timeOffset) / Double(lib.state.duration) * 100
            }
        }
        data.isFavorite = !lib.removed
        data.lastPlayedDate = lib.state.lastWatched.map { StremioISO8601.string(from: $0.date) }
        item.userData = data
    }

    private func paintSeriesShell(
        meta: StremioMeta,
        library: StremioKit.LibraryItem?,
        seasonPosters: [Int: URL]
    ) {
        let videos = meta.sortedVideos
        let seasonNumbers = Array(Set(videos.compactMap(\.season))).sorted()
        seasons = seasonNumbers.map { number in
            var seasonItem = Item(id: "\(meta.id):season:\(number)", name: L("Season %@", "\(number)"), type: "Season")
            seasonItem.indexNumber = number
            seasonItem.seriesId = meta.id
            // Map déjà fusionnée : poster saison TMDB > affiche série (sinon placeholder).
            if let poster = seasonPosters[number]?.absoluteString {
                seasonItem.imageTags = ["primary": poster]
            }
            if StremioLibraryBridge.isSeasonFullyWatched(from: meta, season: number, library: library) {
                var data = seasonItem.userData ?? UserData()
                data.played = true
                seasonItem.userData = data
            }
            return seasonItem
        }
        let upNext = StremioLibraryBridge.nextUpEpisode(
            from: meta,
            library: library,
            requireReleased: prefs.markUnaired
        )
        nextUp = upNext
        if let current = season, let refreshed = seasons.first(where: { $0.id == current.id }) {
            season = refreshed
        } else {
            season = seasons.first { $0.indexNumber == upNext?.parentIndexNumber }
                ?? seasons.first { ($0.indexNumber ?? 0) > 0 }
                ?? seasons.first
        }
    }

    /// After finishing an episode: focus the next one's card (still, title, overview).
    private func focusNextEpisodeIfNeeded() {
        guard DetailArrival.focusNextEpisode else { return }
        DetailArrival.focusNextEpisode = false
        guard shown.isSeries, let id = nextUp?.id, episodes.contains(where: { $0.id == id }) else {
            playFocused = true
            return
        }
        // Defer so the episode row is in the hierarchy before focus moves.
        pendingEpisodeFocus = id
    }

    private func clearEpisodeFocusRequest() {
        guard DetailArrival.focusNextEpisode else { return }
        DetailArrival.focusNextEpisode = false
        playFocused = true
    }

    private func loadEpisodesStremio(
        meta: StremioMeta,
        library: StremioKit.LibraryItem? = nil,
        applyTMDB: Bool = true
    ) async {
        guard let seasonNumber = season?.indexNumber else {
            episodes = []
            return
        }
        let row = library ?? session.services.library.item(
            matching: meta.libraryLookupIDs + [shown.stremioID],
            nameHint: meta.name
        )
        var loaded = StremioLibraryBridge.episodes(
            from: meta,
            season: seasonNumber,
            library: row
        )
        guard applyTMDB else {
            episodes = loaded
            return
        }
        // Titres / synopsis FR via TMDB (Cinemeta reste en anglais).
        let fr = await session.services.tmdb.episodes(stremioID: meta.tmdbLookupID, season: seasonNumber)
        if !fr.isEmpty {
            let byNumber = Dictionary(uniqueKeysWithValues: fr.map { ($0.episodeNumber, $0) })
            loaded = loaded.map { episode in
                guard let number = episode.indexNumber, let hit = byNumber[number] else { return episode }
                var updated = episode
                if let name = hit.name, !name.isEmpty { updated.name = name }
                if let overview = hit.overview, !overview.isEmpty { updated.overview = overview }
                if updated.runTimeTicks == nil, let minutes = hit.runtimeMinutes, minutes > 0 {
                    updated.runTimeTicks = Int64(minutes) * 600_000_000
                }
                if updated.imageTags?["primary"] == nil || updated.imageTags?["primary"] == meta.poster,
                   let still = hit.stillURL?.absoluteString {
                    updated.imageTags = (updated.imageTags ?? [:]).merging(["primary": still]) { _, new in new }
                }
                return updated
            }
        }
        episodes = loaded
    }

    private func loadEpisodes() async {
        if let full, let meta = try? await session.services.metas.meta(
            type: full.stremioType, id: full.stremioID, addons: session.services.installed
        ) {
            await loadEpisodesStremio(meta: meta)
        }
    }

    private func setPlayed(_ played: Bool) async {
        let key = shown.isEpisode
            ? (shown.seriesId ?? StremioMeta.seriesID(fromEpisodeID: shown.stremioID))
            : shown.stremioID
        let ctx = (shown.isEpisode || shown.isSeries)
            ? await StremioLibraryBridge.episodeLibraryContext(for: shown, session: session)
            : nil
        let existing = session.services.library.item(
            matching: (ctx?.lookupIDs ?? []) + [key, shown.stremioID],
            nameHint: shown.seriesName ?? shown.name
        )
        if shown.isEpisode, let ctx {
            // Bitfield épisode : ne pas passer par markUnwatched (raz timesWatched série).
            let row = StremioLibraryBridge.markingEpisode(
                shown,
                watched: played,
                existing: existing,
                episodeIDs: ctx.episodeIDs,
                preferredLibraryID: ctx.preferredLibraryID
            )
            if played {
                await session.services.library.markWatched(row)
            } else {
                await session.services.library.recordProgress(item: row, debounce: false)
            }
        } else if shown.isSeries, let ctx {
            // Coche header série → toute la bitfield (sinon cartes épisode inchangées).
            let row = StremioLibraryBridge.markingSeries(
                shown,
                watched: played,
                existing: existing,
                episodeIDs: ctx.episodeIDs,
                preferredLibraryID: ctx.preferredLibraryID
            )
            if played {
                await session.services.library.markWatched(row)
            } else {
                await session.services.library.markUnwatched(row)
            }
        } else {
            let row = StremioLibraryBridge.item(
                from: shown,
                positionSeconds: played
                    ? (existing?.state.durationSeconds ?? max(1, Double(shown.runTimeTicks ?? 0) / 10_000_000))
                    : 0,
                durationSeconds: existing?.state.durationSeconds
                    ?? max(1, Double(shown.runTimeTicks ?? 0) / 10_000_000),
                existing: existing,
                preferredLibraryID: ctx?.preferredLibraryID
            )
            if played {
                await session.services.library.markWatched(row)
            } else {
                await session.services.library.markUnwatched(row)
            }
        }
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        await load(forcePull: false)
    }

    private func setFavourite(_ favourite: Bool) async {
        let key = shown.isEpisode
            ? (shown.seriesId ?? StremioMeta.seriesID(fromEpisodeID: shown.stremioID))
            : shown.stremioID
        let ctx = (shown.isEpisode || shown.isSeries)
            ? await StremioLibraryBridge.episodeLibraryContext(for: shown, session: session)
            : nil
        let existing = session.services.library.item(
            matching: (ctx?.lookupIDs ?? []) + [key, shown.stremioID],
            nameHint: shown.seriesName ?? shown.name
        )
        let row = StremioLibraryBridge.item(
            from: shown,
            positionSeconds: existing?.state.positionSeconds ?? 0,
            durationSeconds: existing?.state.durationSeconds
                ?? max(1, Double(shown.runTimeTicks ?? 0) / 10_000_000),
            existing: existing,
            preferredLibraryID: ctx?.preferredLibraryID
        )
        await session.services.library.setInLibrary(row, included: favourite)
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        await load(forcePull: false)
    }

    private func clock(_ ms: Double) -> String {
        let seconds = Int(ms / 1000)
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// Picker saison : frontière d’invalidation (sélection / poster) hors du body `DetailView`.
private struct SeasonPosterPicker: View {
    let candidate: Item
    let selected: Bool
    let size: CGSize
    let onSelect: () -> Void

    var body: some View {
        let url = ArtURL.poster(candidate, height: Int(size.height * 2))
        VStack(spacing: Theme.px(10)) {
            Button(action: onSelect) {
                RemoteImage(url: url, targetSize: size)
                    // Force reload when URL passe de nil → poster (CachedImage.task(id:) suit aussi).
                    .id(url?.absoluteString ?? "season-poster-empty")
                    .overlay(alignment: .bottomLeading) {
                        WatchedBadge()
                            .padding(Theme.px(8))
                            .opacity(candidate.userData?.played == true ? 1 : 0)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                            .stroke(
                                selected ? Color.white.opacity(0.85) : Color.white.opacity(0.12),
                                lineWidth: Theme.px(selected ? 2 : 1)
                            )
                    )
                    .opacity(selected ? 1 : 0.72)
                    .animation(Motion.ease(Motion.fast), value: selected)
            }
            .buttonStyle(CardStyle(radius: Theme.px(10)))

            Text(candidate.name ?? L("Season"))
                .font(Theme.font(Theme.sm, selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : Theme.gray200)
                .lineLimit(1)
                .frame(width: size.width)
                .animation(Motion.ease(Motion.fast), value: selected)
        }
    }
}

/// The title's backdrop over the top 85% of the screen, under the rail, shaded into the page.
struct ItemBackdrop: View {
    @EnvironmentObject private var session: Session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: Item
    /// Over the background from artwork: the art fades out into it, rather than into the page's
    /// colour, which would cover the blurred art beneath (as the web app's `data-art-wash` does).
    var overArtwork = false

    private static var height: CGFloat { Theme.px(612) + Theme.topBarInset }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width + Theme.railInset, Self.height * 2.6)
            ZStack(alignment: .bottom) {
                RemoteImage(url: ArtURL.backdrop(item, height: 1080))
                    .frame(width: width, height: Self.height)
                    .id(item.id)
                    .transition(.opacity)
                    .mask(
                        LinearGradient(
                            stops: [.init(color: .clear, location: 0), .init(color: .black, location: Theme.px(192) / width)],
                            startPoint: .start,
                            endPoint: .end
                        )
                    )
                    // Over the artwork, it fades out downwards and towards the details too.
                    .mask(
                        LinearGradient(
                            stops: overArtwork
                                ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)]
                                : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .mask(
                        LinearGradient(
                            stops: overArtwork
                                ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)]
                                : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                            startPoint: .start,
                            endPoint: .end
                        )
                    )
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if !overArtwork {
                LinearGradient(
                    stops: [
                        .init(color: Theme.background, location: 0),
                        .init(color: Theme.background.opacity(0.6), location: 0.4),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .start,
                    endPoint: .end
                )
                LinearGradient(
                    stops: [
                        .init(color: Theme.background, location: 0),
                        .init(color: Theme.background.opacity(0.7), location: 0.5),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .bottom,
                    endPoint: .top
                )
                .frame(height: Self.height * 3 / 4)
                }
            }
            .frame(height: Self.height)
        }
        .frame(height: Self.height)
        .padding(.leading, -Theme.railInset)
        // Up under the top bar too, where there is one.
        .padding(.top, -Theme.topBarInset)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(Motion.heroCrossfade(reduceMotion: reduceMotion), value: item.id)
    }
}

/// Badge « Vu » sur still d’épisode / affiche de saison entièrement vue.
private struct WatchedBadge: View {
    var body: some View {
        HStack(spacing: Theme.px(6)) {
            Image(systemName: "checkmark")
                .font(.system(size: Theme.px(11), weight: .bold))
            Text(L("Watched"))
                .font(Theme.font(Theme.xs, .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Theme.px(10))
        .padding(.vertical, Theme.px(6))
        .background(Capsule().fill(Theme.brand500.opacity(0.92)))
    }
}

/// Rail d’épisodes isolé — `@FocusState` local (ne reconstruit pas toute la fiche Detail).
private struct EpisodeRail: View {
    let episodes: [Item]
    @Binding var pendingFocus: String?
    let onPlay: (Item) -> Void
    @FocusState private var focusedEpisodeID: String?

    /// Marge viewport gauche : place pour `focusLift` + anneau. Contrairement à `pagePadding`,
    /// elle ne défile pas — un `scrollTo(..., .leading)` ne colle plus la still au rail.
    private static var leadingFocusMargin: CGFloat {
        let scaleBleed = WideCard.size.width * (Motion.cardFocusScale - 1) / 2
        let ringBleed = Theme.ringOffset + Theme.ringWidth
        return max(pageInset, scaleBleed + ringBleed)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(episodes) { episode in
                        EpisodeCard(focusedID: $focusedEpisodeID, episode: episode) {
                            onPlay(episode)
                        }
                        .id(episode.id)
                    }
                }
                .padding(.vertical, Theme.px(8))
            }
            // Marges scroll stables (pas de padding contenu) : le focus scale reste hors du menu.
            .contentMargins(.leading, Self.leadingFocusMargin, for: .scrollContent)
            .contentMargins(.trailing, pageMargin, for: .scrollContent)
            .edgeToEdge()
            .focusSection()
            .onChange(of: pendingFocus) { _, id in
                guard let id else { return }
                proxy.scrollTo(id, anchor: .leading)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(80))
                    guard !Task.isCancelled else { return }
                    focusedEpisodeID = id
                    pendingFocus = nil
                }
            }
            // Pas de scrollTo à chaque focus : collait l’épisode au bord gauche et faisait
            // déborder l’image (scale 1.06) sur le menu. tvOS ramène déjà la carte visible.
        }
    }
}

/// An episode in the row: its still with how far it got, its number and name, length and score,
/// and its synopsis. Unreleased episodes show their air date (Home Upcoming style).
struct EpisodeCard: View {
    @Environment(\.cardChrome) private var chrome
    var focusedID: FocusState<String?>.Binding
    let episode: Item
    let action: () -> Void

    private var focused: Bool { focusedID.wrappedValue == episode.id }

    /// Spoiler blur: an episode not started, until it has focus.
    private var hidden: Bool { chrome.blurSpoilers && episode.unstarted && !focused }

    /// Date de sortie si l’épisode n’est pas encore diffusé.
    private var upcomingAirDate: Date? {
        guard !StremioLibraryBridge.isReleased(episode) else { return nil }
        return StremioLibraryBridge.airDate(episode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    RemoteImage(url: ArtURL.poster(episode, height: Int(WideCard.size.height * 2)))
                        .frame(width: WideCard.size.width, height: WideCard.size.height)
                        .blur(radius: hidden ? Theme.px(12) : 0, opaque: true)
                        .animation(Motion.ease(Motion.base), value: hidden)
                    if let progress = episode.userData?.playedPercentage, progress > 0, episode.userData?.played != true {
                        PlaybackProgressBar(progress: progress)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let airs = upcomingAirDate {
                        Text(airs.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(AppLanguage.locale)))
                            .font(Theme.font(Theme.xs, .semibold))
                            .padding(.horizontal, Theme.px(8))
                            .padding(.vertical, Theme.px(3))
                            .background(Capsule().fill(.black.opacity(0.75)))
                            .padding(Theme.px(8))
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if episode.userData?.played == true {
                        WatchedBadge()
                            .padding(Theme.px(10))
                    }
                }
                .frame(width: WideCard.size.width, height: WideCard.size.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous))
            }
            .buttonStyle(CardStyle(radius: Theme.px(12)))
            .focused(focusedID, equals: episode.id)
            .itemMenu(episode, onPage: true)
            VStack(alignment: .leading, spacing: Theme.px(3)) {
                Text([episode.indexNumber.map { "\($0)." }, episode.name].compactMap { $0 }.joined(separator: " "))
                    .font(Theme.font(Theme.sm, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .blur(radius: hidden ? Theme.px(5) : 0)
                    .animation(Motion.ease(Motion.base), value: hidden)
                HStack(spacing: Theme.px(8)) {
                    if let airs = upcomingAirDate {
                        Text(airs.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLanguage.locale)))
                        Text(untilLabel(airs))
                    } else {
                        if let runtime = episode.runtimeText { Text(runtime) }
                        if let score = episode.communityRating, score > 0 {
                            HStack(spacing: Theme.px(3)) {
                                Image(systemName: "star.fill").foregroundStyle(Theme.star).font(.system(size: Theme.px(10)))
                                Text(String(format: "%.1f", score))
                            }
                        }
                        if let left = episode.timeLeft { Text(left) }
                    }
                }
                .font(Theme.font(Theme.xs))
                .foregroundStyle(Theme.gray400)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                if let overview = episode.overview, !overview.isEmpty {
                    Text(overview)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(3)
                        .minimumScaleFactor(0.9)
                        .blur(radius: hidden ? Theme.px(5) : 0)
                        .animation(Motion.ease(Motion.base), value: hidden)
                }
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: WideCard.size.width, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A cast member: a round picture, their name and role.
struct PersonCard: View {
    let person: Person
    let url: URL?

    var body: some View {
        VStack(spacing: Theme.px(8)) {
            ZStack {
                Circle().fill(Theme.gray900)
                Text(initials).font(Theme.font(Theme.lg, .semibold)).foregroundStyle(Theme.gray400)
                if let url {
                    CachedImage(url: url) { phase in
                        if case .success(let image) = phase { image.resizable().aspectRatio(contentMode: .fill) }
                    }
                }
            }
            .frame(width: Theme.px(96), height: Theme.px(96))
            .clipShape(Circle())
            .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: Theme.px(1)))
            Text(person.name ?? "")
                .font(Theme.font(Theme.xs, .medium))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.center)
            if let role = person.role, !role.isEmpty {
                Text(role)
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: Theme.px(120))
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        (person.name ?? "").split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

