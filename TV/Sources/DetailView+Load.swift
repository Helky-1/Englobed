import EnglobeDCore
import StremioKit
import SwiftUI

extension DetailView {
    // MARK: Loading

    func load(forcePull: Bool = false) async {
        loadGeneration += 1
        let generation = loadGeneration
        await loadStremio(forcePull: forcePull, generation: generation)
    }

    func loadStremio(forcePull: Bool = false, generation: Int) async {
        let contentId = item.id
        if full == nil { loading = true }
        loadError = nil
        defer {
            if contentId == item.id, generation == loadGeneration { loading = false }
        }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }
        let addons = session.services.installed
        guard !addons.isEmpty else {
            if full == nil {
                loadError = session.services.addonsError ?? L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            }
            return
        }

        let type = item.stremioType
        let id = item.stremioID
        let cacheKey = "\(type):\(id)"

        // SWR : peindre depuis le cache mémoire, puis revalider.
        var seedTMDB: TMDBDisplay?
        let hadCachePaint: Bool
        if let cached = DetailSheetMemory.value(for: cacheKey) {
            seedTMDB = cached.tmdb
            applyCachedSheet(cached, contentId: contentId, generation: generation)
            hadCachePaint = true
            guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }
        } else {
            hadCachePaint = false
        }

        async let pullOk: Bool = {
            _ = try? await session.services.library.pull(force: forcePull)
            return true
        }()
        async let metaFetch: StremioMeta? = {
            try? await session.services.metas.meta(type: type, id: id, addons: addons)
        }()
        _ = await pullOk
        guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }
        guard let fetchedMeta = await metaFetch else {
            if full == nil {
                loadError = reachability.isOnline
                    ? L("This title couldn't be found.")
                    : L("You're offline. Check the network and try again.")
            }
            return
        }
        guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }

        meta = fetchedMeta
        let lib = session.services.library.item(
            matching: fetchedMeta.libraryLookupIDs + [id],
            nameHint: fetchedMeta.name
        )
        let episodeIDs = fetchedMeta.sortedVideos.map(\.id)
        // Ne pas rétrograder une fiche déjà enrichie (cache) avant la passe TMDB fraîche.
        var painted = fetchedMeta.asItem(tmdb: seedTMDB)
        applyLibraryUserData(lib, to: &painted, episodeIDs: episodeIDs)
        if full != painted { full = painted }
        similar = []

        let isSeries = fetchedMeta.type.caseInsensitiveCompare("series") == .orderedSame
        if isSeries {
            // Conserve les posters déjà peints (cache SWR) jusqu’à la passe TMDB.
            paintSeriesShell(
                meta: fetchedMeta,
                library: lib,
                seasonPosters: currentSeasonPosterURLs()
            )
            if !hadCachePaint || episodes.isEmpty {
                await loadEpisodesStremio(meta: fetchedMeta, library: lib, applyTMDB: false, generation: generation)
                guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }
            } else {
                // Cache déjà affiché : rafraîchir seulement les userData épisodes.
                refreshEpisodeUserData(meta: fetchedMeta, library: lib)
            }
            focusNextEpisodeIfNeeded()
        } else {
            if !seasons.isEmpty { seasons = [] }
            if !episodes.isEmpty { episodes = [] }
            if nextUp != nil { nextUp = nil }
            clearEpisodeFocusRequest()
        }
        inheritAnimeMetadata(from: painted)

        // Passe 2 — TMDB enrich ∥ posters saisons.
        async let tmdbTask = session.services.tmdb.enrich(stremioID: fetchedMeta.tmdbLookupID, type: type)
        async let postersTask: [Int: URL] = {
            guard isSeries else { return [:] }
            return await session.services.tmdb.seasonPosters(stremioID: fetchedMeta.tmdbLookupID)
        }()
        let tmdb = await tmdbTask
        let fetchedPosters = await postersTask
        guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }
        if tmdb == nil, let err = session.services.tmdb.lastError {
            AppLog.warn("tmdb", err)
        }

        var enriched = fetchedMeta.asItem(tmdb: tmdb)
        applyLibraryUserData(lib, to: &enriched, episodeIDs: episodeIDs)
        if full != enriched { full = enriched }

        var paintedSeasonPosters: [Int: URL] = [:]
        if isSeries {
            let stremioSeasons = Array(Set(fetchedMeta.sortedVideos.compactMap(\.season))).sorted()
            let seriesFallback = tmdb?.posterURL
                ?? fetchedMeta.poster.flatMap(URL.init(string:))
            AppLog.info(
                "tmdb",
                "posters: stremio=\(stremioSeasons) tmdbKeys=\(fetchedPosters.keys.sorted()) "
                    + "fallback=\(seriesFallback?.lastPathComponent ?? "nil") "
                    + "token=\(TMDBAuth.isConfigured ? "ok" : "missing")"
            )
            for number in stremioSeasons where fetchedPosters[number] == nil {
                AppLog.info("tmdb", "saison \(number): pas de clé TMDB → fallback série")
            }
            paintedSeasonPosters = LiveTMDBService.displaySeasonPosters(
                tmdbPosters: fetchedPosters,
                stremioSeasonNumbers: stremioSeasons,
                seriesPoster: seriesFallback
            )
            if paintedSeasonPosters.isEmpty, let err = session.services.tmdb.lastError {
                AppLog.warn("tmdb", "posters saison: \(err)")
            }
            let postersChanged = seasonPostersFingerprint(paintedSeasonPosters)
                != seasonPostersFingerprint(currentSeasonPosterURLs())
            if postersChanged {
                paintSeriesShell(meta: fetchedMeta, library: lib, seasonPosters: paintedSeasonPosters)
            }
            await mergeTMDBEpisodesIfNeeded(
                meta: fetchedMeta,
                library: lib,
                generation: generation
            )
        }
        inheritAnimeMetadata(from: enriched)

        DetailSheetMemory.insert(
            CachedDetailSheet(meta: fetchedMeta, tmdb: tmdb, seasonPosters: paintedSeasonPosters),
            for: cacheKey
        )
        guard !isSeries, tmdb != nil else { return }
        await loadSimilar(meta: fetchedMeta, type: type, contentId: contentId, generation: generation)
    }

    func loadSimilar(meta: StremioMeta, type: String, contentId: String, generation: Int) async {
        let recommendations = await session.services.tmdb.recommendations(
            stremioID: meta.tmdbLookupID,
            type: type
        )
        guard generation == loadGeneration, !Task.isCancelled, contentId == item.id else { return }
        let items = recommendations.compactMap { $0.asMediaItem() }
        if similar != items { similar = items }
    }

    func applyCachedSheet(_ cached: CachedDetailSheet, contentId: String, generation: Int) {
        guard generation == loadGeneration, contentId == item.id else { return }
        meta = cached.meta
        let lib = session.services.library.item(
            matching: cached.meta.libraryLookupIDs + [item.stremioID],
            nameHint: cached.meta.name
        )
        let episodeIDs = cached.meta.sortedVideos.map(\.id)
        var painted = cached.meta.asItem(tmdb: cached.tmdb)
        applyLibraryUserData(lib, to: &painted, episodeIDs: episodeIDs)
        if full != painted { full = painted }
        let isSeries = cached.meta.type.caseInsensitiveCompare("series") == .orderedSame
        if isSeries {
            paintSeriesShell(meta: cached.meta, library: lib, seasonPosters: cached.seasonPosters)
            let seasonNumber = season?.indexNumber
            if let seasonNumber {
                var loaded = StremioLibraryBridge.episodes(
                    from: cached.meta,
                    season: seasonNumber,
                    library: lib
                )
                if let fr = seasonTMDBByNumber[seasonNumber], !fr.isEmpty {
                    loaded = overlayTMDB(on: loaded, fr: fr, seriesPoster: cached.meta.poster)
                }
                if episodes != loaded { episodes = loaded }
            }
            focusNextEpisodeIfNeeded()
        } else {
            if !seasons.isEmpty { seasons = [] }
            if !episodes.isEmpty { episodes = [] }
            if nextUp != nil { nextUp = nil }
        }
        inheritAnimeMetadata(from: painted)
    }

    func inheritAnimeMetadata(from series: MediaItem) {
        let inheritedEpisodes = episodes.map { $0.inheritingAnimeMetadata(from: series) }
        if episodes != inheritedEpisodes { episodes = inheritedEpisodes }
        if let currentNextUp = nextUp {
            let inheritedNextUp = currentNextUp.inheritingAnimeMetadata(from: series)
            if currentNextUp != inheritedNextUp { nextUp = inheritedNextUp }
        }
    }

    func applyLibraryUserData(
        _ lib: StremioKit.LibraryItem?,
        to item: inout Item,
        episodeIDs: [String] = []
    ) {
        var data = item.userData ?? UserData()
        guard let lib else {
            // Pas d’entrée bibliothèque : aucune progression ni état « vu » à exposer.
            // Favori (`removed`) et historique sont hors du périmètre de cette réinitialisation.
            guard item.userData != nil else { return }
            data.played = false
            data.playbackPositionTicks = nil
            data.playedPercentage = nil
            data.unplayedItemCount = nil
            item.userData = data
            return
        }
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
            data.playbackPositionTicks = lib.state.timeOffset > 0
                ? Int64(lib.state.timeOffset) * 10_000
                : nil
            data.playedPercentage = lib.state.duration > 0
                ? Double(lib.state.timeOffset) / Double(lib.state.duration) * 100
                : nil
        }
        data.isFavorite = !lib.removed
        data.lastPlayedDate = lib.state.lastWatched.map { StremioISO8601.string(from: $0.date) }
        item.userData = data
    }

    func paintSeriesShell(
        meta: StremioMeta,
        library: StremioKit.LibraryItem?,
        seasonPosters: [Int: URL]
    ) {
        let videos = meta.sortedVideos
        let episodeIDs = videos.map(\.id)
        let flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(library?.state.watched),
            episodeIDs: episodeIDs
        )
        let bySeason = SeasonProgressCalculator.bySeason(
            episodes: videos.map { ($0.id, $0.season ?? 0) },
            flags: flags
        )
        let seasonNumbers = Array(Set(videos.compactMap(\.season))).sorted {
            ($0 == 0 ? Int.max : $0) < ($1 == 0 ? Int.max : $1)
        }
        let built = seasonNumbers.map { number -> Item in
            let name = number == 0 ? L("Specials") : L("Season %@", "\(number)")
            var seasonItem = Item(id: "\(meta.id):season:\(number)", name: name, type: "Season")
            seasonItem.indexNumber = number
            seasonItem.seriesId = meta.id
            // Map déjà fusionnée : poster saison TMDB > affiche série (sinon placeholder).
            if let poster = seasonPosters[number]?.absoluteString {
                seasonItem.imageTags = ["primary": poster]
            }
            if bySeason[number]?.isComplete == true {
                var data = seasonItem.userData ?? UserData()
                data.played = true
                seasonItem.userData = data
            }
            return seasonItem
        }
        if seasons != built { seasons = built }
        applySeasonProgress(bySeason, metaID: meta.id)
        let upNext = StremioLibraryBridge.nextUpEpisode(
            from: meta,
            library: library,
            requireReleased: prefs.markUnaired
        )
        if nextUp != upNext { nextUp = upNext }
        if let current = season, let refreshed = seasons.first(where: { $0.id == current.id }) {
            if season != refreshed { season = refreshed }
        } else {
            let picked = seasons.first { $0.indexNumber == upNext?.parentIndexNumber }
                ?? seasons.first { ($0.indexNumber ?? 0) > 0 }
                ?? seasons.first
            if season != picked { season = picked }
        }
    }

    func applySeasonProgress(_ bySeason: [Int: SeasonProgress], metaID: String) {
        var mapped: [String: SeasonProgress] = [:]
        for (number, progress) in bySeason {
            mapped["\(metaID):season:\(number)"] = progress
        }
        if seasonProgressById != mapped { seasonProgressById = mapped }
    }

    /// After finishing an episode: focus the next one's card (still, title, overview).
    func focusNextEpisodeIfNeeded() {
        guard DetailArrival.focusNextEpisode else { return }
        DetailArrival.focusNextEpisode = false
        guard shown.isSeries, let id = nextUp?.id, episodes.contains(where: { $0.id == id }) else {
            return
        }
        // Defer so the episode row is in the hierarchy before focus moves.
        pendingEpisodeFocus = id
    }

    func clearEpisodeFocusRequest() {
        guard DetailArrival.focusNextEpisode else { return }
        DetailArrival.focusNextEpisode = false
    }

    func loadEpisodesStremio(
        meta: StremioMeta,
        library: StremioKit.LibraryItem? = nil,
        applyTMDB: Bool = true,
        generation: Int? = nil
    ) async {
        let gen = generation ?? loadGeneration
        guard let seasonNumber = season?.indexNumber else {
            if !episodes.isEmpty { episodes = [] }
            return
        }
        let seasonID = season?.id
        let row = library ?? session.services.library.item(
            matching: meta.libraryLookupIDs + [shown.stremioID],
            nameHint: meta.name
        )
        var loaded = StremioLibraryBridge.episodes(
            from: meta,
            season: seasonNumber,
            library: row
        )
        if let cached = seasonTMDBByNumber[seasonNumber], !cached.isEmpty {
            loaded = overlayTMDB(on: loaded, fr: cached, seriesPoster: meta.poster)
            if episodes != loaded { episodes = loaded }
            return
        }
        guard applyTMDB else {
            if episodes != loaded { episodes = loaded }
            return
        }
        if episodes != loaded { episodes = loaded }
        let fr = await session.services.tmdb.episodes(stremioID: meta.tmdbLookupID, season: seasonNumber)
        guard gen == loadGeneration, !Task.isCancelled, season?.id == seasonID else { return }
        guard !fr.isEmpty else { return }
        seasonTMDBByNumber[seasonNumber] = fr
        let merged = overlayTMDB(on: loaded, fr: fr, seriesPoster: meta.poster)
        if episodes != merged { episodes = merged }
    }

    /// Second passage TMDB : fusionne dans les cartes existantes (mêmes ids), sans 2ᵉ shell.
    func mergeTMDBEpisodesIfNeeded(
        meta: StremioMeta,
        library: StremioKit.LibraryItem?,
        generation: Int
    ) async {
        guard let seasonNumber = season?.indexNumber else { return }
        let seasonID = season?.id
        if let cached = seasonTMDBByNumber[seasonNumber], !cached.isEmpty {
            let merged = overlayTMDB(on: episodes, fr: cached, seriesPoster: meta.poster)
            if episodes != merged { episodes = merged }
            return
        }
        let fr = await session.services.tmdb.episodes(stremioID: meta.tmdbLookupID, season: seasonNumber)
        guard generation == loadGeneration, !Task.isCancelled, season?.id == seasonID else { return }
        guard !fr.isEmpty else { return }
        seasonTMDBByNumber[seasonNumber] = fr
        let base = episodes.isEmpty
            ? StremioLibraryBridge.episodes(from: meta, season: seasonNumber, library: library)
            : episodes
        let merged = overlayTMDB(on: base, fr: fr, seriesPoster: meta.poster)
        if episodes != merged { episodes = merged }
    }

    func loadEpisodes() async {
        guard let meta else { return }
        await loadEpisodesStremio(meta: meta, applyTMDB: true)
    }

    func overlayTMDB(
        on episodes: [Item],
        fr: [TMDBEpisodeDisplay],
        seriesPoster: String?
    ) -> [Item] {
        guard !fr.isEmpty else { return episodes }
        let byNumber = Dictionary(uniqueKeysWithValues: fr.map { ($0.episodeNumber, $0) })
        return episodes.map { episode in
            guard let number = episode.indexNumber, let hit = byNumber[number] else { return episode }
            let base = EpisodeDisplayFields(
                id: episode.id,
                name: episode.name,
                overview: episode.overview,
                stillURL: episode.imageTags?["primary"],
                runtimeMinutes: episode.runTimeTicks.map { Int($0 / 600_000_000) }
            )
            guard let merged = EpisodeTMDBMerge.apply(
                base: base,
                tmdbName: hit.name,
                tmdbOverview: hit.overview,
                tmdbStillURL: hit.stillURL?.absoluteString,
                tmdbRuntimeMinutes: hit.runtimeMinutes,
                seriesPosterURL: seriesPoster
            ) else { return episode }
            var updated = episode
            updated.name = merged.name
            updated.overview = merged.overview
            if let still = merged.stillURL {
                updated.imageTags = (updated.imageTags ?? [:]).merging(["primary": still]) { _, new in new }
            }
            if let minutes = merged.runtimeMinutes, minutes > 0 {
                updated.runTimeTicks = Int64(minutes) * 600_000_000
            }
            return updated
        }
    }

    func currentSeasonPosterURLs() -> [Int: URL] {
        var map: [Int: URL] = [:]
        for season in seasons {
            guard let number = season.indexNumber,
                  let raw = season.imageTags?["primary"],
                  let url = URL(string: raw) else { continue }
            map[number] = url
        }
        return map
    }

    func seasonPostersFingerprint(_ posters: [Int: URL]) -> String {
        posters.keys.sorted().map { "\($0)=\(posters[$0]?.absoluteString ?? "")" }.joined(separator: "|")
    }

}
