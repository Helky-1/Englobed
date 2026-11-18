import Foundation
import StremioKit

enum StremioLibraryBridge {
    /// Construit / met à jour une ligne `libraryItem` à partir de la lecture en cours.
    /// Conserve le titre / poster existants quand l’item joué est incomplet (évite les `tt…` sans affiche).
    ///
    /// `episodeIDs` (meta.sortedVideos) permet d’écrire `state.watched` — sans ça, la fiche
    /// série ne peut pas afficher durablement les coches « vu » (seul `video_id` courant reste).
    static func item(
        from playable: Item,
        positionSeconds: Double,
        durationSeconds: Double,
        existing: LibraryItem?,
        episodeIDs: [String]? = nil,
        preferredLibraryID: String? = nil
    ) -> LibraryItem {
        let now = FlexibleDate(Date())
        let isSeries = playable.isEpisode || playable.isSeries
        let seriesID = playable.isEpisode
            ? (playable.seriesId ?? StremioMeta.seriesID(fromEpisodeID: playable.stremioID))
            : playable.stremioID
        let type = isSeries ? "series" : "movie"
        // Toujours réécrire la ligne cloud existante (`tt…`) plutôt que créer un doublon `tmdb:…`.
        let id = existing?._id
            ?? preferredLibraryID
            ?? seriesID

        var state = existing?.state ?? LibraryState()
        let durationMs = UInt64(max(0, durationSeconds * 1000))
        var offsetMs = UInt64(max(0, positionSeconds * 1000))

        // Stremio player : nouvel épisode → reset flaggedWatched (sinon isWatched colle sur le suivant).
        if playable.isEpisode, state.video_id != playable.stremioID {
            state.flaggedWatched = 0
            state.timeWatched = 0
        }

        let watched = durationMs > 0 && Double(offsetMs) >= Double(durationMs) * LibraryState.watchedThreshold
        if watched {
            offsetMs = durationMs
            if state.flaggedWatched == 0 {
                state.flaggedWatched = 1
                state.timesWatched = state.timesWatched &+ 1
            }
            if playable.isEpisode, let ids = episodeIDs, !ids.isEmpty {
                state.watched = WatchedBitfield.marking(
                    videoID: playable.stremioID,
                    watched: true,
                    raw: state.watched,
                    episodeIDs: ids
                )
            }
        }
        state.timeOffset = offsetMs
        if durationMs > 0 { state.duration = durationMs }
        state.lastWatched = now
        if playable.isEpisode {
            state.video_id = playable.stremioID
        }

        let rawName = playable.isEpisode ? (playable.seriesName ?? playable.name) : playable.name
        return LibraryItem(
            _id: id,
            name: bestName(new: rawName, existing: existing?.name, id: id),
            type: type,
            poster: playable.tag("Primary") ?? existing?.poster,
            removed: false,
            temp: false,
            _ctime: existing?._ctime ?? now,
            _mtime: now,
            state: state
        )
    }

    /// Contexte meta pour écrire la bitfield + retrouver la ligne bibliothèque (`tt…` / `tmdb:…`).
    struct EpisodeLibraryContext {
        let episodeIDs: [String]
        let lookupIDs: [String]
        /// `_id` bibliothèque préféré (IMDb si dispo — aligné Stremio cloud).
        let preferredLibraryID: String
    }

    /// Ids vidéo ordonnés (meta) pour écrire / lire la bitfield d’une série.
    @MainActor
    static func episodeIDs(for playable: Item, session: Session) async -> [String]? {
        await episodeLibraryContext(for: playable, session: session)?.episodeIDs
    }

    @MainActor
    static func episodeLibraryContext(for playable: Item, session: Session) async -> EpisodeLibraryContext? {
        guard playable.isEpisode || playable.isSeries else { return nil }
        let seriesID = playable.isEpisode
            ? (playable.seriesId ?? StremioMeta.seriesID(fromEpisodeID: playable.stremioID))
            : playable.stremioID
        let addons = session.services.installed
        guard !addons.isEmpty,
              let meta = try? await session.services.metas.meta(
                type: "series", id: seriesID, addons: addons
              )
        else { return nil }
        let ids = meta.sortedVideos.map(\.id)
        guard !ids.isEmpty else { return nil }
        let imdb = meta.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let preferred = (imdb?.isEmpty == false ? imdb! : meta.id)
        return EpisodeLibraryContext(
            episodeIDs: ids,
            lookupIDs: meta.libraryLookupIDs + [seriesID, playable.stremioID],
            preferredLibraryID: preferred
        )
    }

    /// Marque un épisode vu / non vu dans la bitfield (menu / fiche), en conservant le reste de l’état.
    static func markingEpisode(
        _ playable: Item,
        watched: Bool,
        existing: LibraryItem?,
        episodeIDs: [String],
        preferredLibraryID: String? = nil
    ) -> LibraryItem {
        let duration = existing?.state.durationSeconds
            ?? max(1, Double(playable.runTimeTicks ?? 0) / 10_000_000)
        var row = item(
            from: playable,
            positionSeconds: watched ? duration : 0,
            durationSeconds: duration,
            existing: existing,
            episodeIDs: episodeIDs,
            preferredLibraryID: preferredLibraryID
        )
        if playable.isEpisode, !episodeIDs.isEmpty {
            row.state.watched = WatchedBitfield.marking(
                videoID: playable.stremioID,
                watched: watched,
                raw: existing?.state.watched ?? row.state.watched,
                episodeIDs: episodeIDs
            )
        }
        if watched {
            row.state.flaggedWatched = max(1, row.state.flaggedWatched)
            if row.state.timesWatched == 0 { row.state.timesWatched = 1 }
            row.state.timeOffset = row.state.duration > 0 ? row.state.duration : row.state.timeOffset
        } else {
            row.state.flaggedWatched = 0
            row.state.timeOffset = 0
            // Ne pas raz timesWatched global : d’autres épisodes peuvent rester vus.
        }
        return row
    }

    /// Marque toute la série vue / non vue : bitfield complète (sinon la coche header
    /// ne met à jour que `flaggedWatched` et les cartes épisode restent fausses).
    static func markingSeries(
        _ series: Item,
        watched: Bool,
        existing: LibraryItem?,
        episodeIDs: [String],
        preferredLibraryID: String? = nil
    ) -> LibraryItem {
        let duration = existing?.state.durationSeconds
            ?? max(1, Double(series.runTimeTicks ?? 0) / 10_000_000)
        var row = item(
            from: series,
            positionSeconds: watched ? duration : 0,
            durationSeconds: duration,
            existing: existing,
            preferredLibraryID: preferredLibraryID
        )
        if !episodeIDs.isEmpty {
            row.state.watched = WatchedBitfield.encode(
                watchedFlags: episodeIDs.map { _ in watched },
                episodeIDs: episodeIDs
            )
        }
        if watched {
            row.state.flaggedWatched = max(1, row.state.flaggedWatched)
            if row.state.timesWatched == 0 { row.state.timesWatched = 1 }
            row.state.timeOffset = row.state.duration > 0 ? row.state.duration : row.state.timeOffset
            if row.state.video_id == nil { row.state.video_id = episodeIDs.last }
        } else {
            row.state.flaggedWatched = 0
            row.state.timeOffset = 0
            row.state.timesWatched = 0
            row.state.video_id = nil
            if episodeIDs.isEmpty { row.state.watched = nil }
        }
        return row
    }

    static func asContinueItem(_ library: LibraryItem) -> Item {
        var item = Item(id: library.state.video_id ?? library._id, name: library.name, type: library.type == "series" ? "Series" : "Movie")
        if library.type == "series", let video = library.state.video_id {
            item.type = "Episode"
            item.seriesId = library._id
            item.seriesName = library.name
            item.id = video
            let parts = video.split(separator: ":").map(String.init)
            if parts.count >= 2, let ep = Int(parts[parts.count - 1]), let se = Int(parts[parts.count - 2]) {
                item.indexNumber = ep
                item.parentIndexNumber = se
            }
        }
        if let poster = library.poster, !poster.isEmpty {
            item.imageTags = ["primary": poster]
        }
        applyLibraryState(library, to: &item, sharedId: library.state.video_id ?? library._id)
        return item
    }

    /// Up Next Stremio — même logique qu’EngloB `StremioProvider.nextUp` /
    /// `StremioNextUp` : séries avec historique « played », hors Continue Watching,
    /// puis `pickNext` (On Deck) sur les épisodes stampés.
    /// `requireReleased` : ignore les épisodes pas encore diffusés (réglage « Wait for episodes to air »).
    @MainActor
    static func buildNextUp(
        library: LiveLibrarySyncService,
        session: Session,
        limit: Int = 24,
        requireReleased: Bool = true
    ) async -> [Item] {
        guard limit > 0 else { return [] }
        let resumableIDs = Set(
            library.continueWatching()
                .filter { $0.type == "series" }
                .map(\._id)
        )
        let candidates = seriesCandidates(
            from: library.libraryBoard(),
            resumableSeriesIDs: resumableIDs
        )
        guard !candidates.isEmpty else { return [] }

        let addons = session.services.installed
        var results: [Item] = []
        results.reserveCapacity(min(limit, candidates.count))
        var seenEpisodeIDs = Set<String>()
        var index = 0
        let concurrency = 4

        while results.count < limit, index < candidates.count {
            let batch = Array(candidates[index..<min(index + concurrency, candidates.count)])
            index += batch.count
            let batchItems: [Item] = await withTaskGroup(of: (Int, Item?).self) { group in
                for (offset, candidate) in batch.enumerated() {
                    group.addTask { @MainActor in
                        let item = await resolveNextUp(
                            candidate: candidate,
                            session: session,
                            addons: addons,
                            requireReleased: requireReleased
                        )
                        return (offset, item)
                    }
                }
                var ordered = Array(repeating: Item?.none, count: batch.count)
                for await (offset, item) in group {
                    ordered[offset] = item
                }
                return ordered.compactMap { $0 }
            }
            for item in batchItems {
                guard results.count < limit else { break }
                guard seenEpisodeIDs.insert(item.id).inserted else { continue }
                results.append(item)
            }
        }
        return results
    }

    /// Enrichit Reprendre la lecture : backdrop / logo série (cartes Logo & Artwork).
    /// `previous` = snapshot Home déjà enrichi — skip meta/TMDB si art + titre déjà bons.
    /// Épisodes absents de la meta ou pas encore diffusés (`requireReleased`) sont exclus.
    @MainActor
    static func enrichContinueItems(
        _ libraries: [LibraryItem],
        session: Session,
        concurrency: Int = 4,
        previous: [Item] = [],
        requireReleased: Bool = true
    ) async -> [Item] {
        guard !libraries.isEmpty else { return [] }
        let addons = session.services.installed
        let limit = max(1, concurrency)
        let previousByID = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        var items = Array(repeating: Item?.none, count: libraries.count)

        var index = 0
        while index < libraries.count {
            let end = min(index + limit, libraries.count)
            let batch = Array(libraries[index..<end])
            let base = index
            await withTaskGroup(of: (Int, Item?).self) { group in
                for (offset, library) in batch.enumerated() {
                    group.addTask { @MainActor in
                        let item = await enrichContinueItem(
                            library,
                            session: session,
                            addons: addons,
                            previous: previousByID[library.state.video_id ?? library._id],
                            requireReleased: requireReleased
                        )
                        return (base + offset, item)
                    }
                }
                for await (at, item) in group {
                    items[at] = item
                }
            }
            index = end
        }
        return items.compactMap { $0 }
    }

    @MainActor
    private static func enrichContinueItem(
        _ library: LibraryItem,
        session: Session,
        addons: [InstalledAddon],
        previous: Item? = nil,
        requireReleased: Bool = true
    ) async -> Item? {
        var item = asContinueItem(library)
        if library.type == "series", let videoID = library.state.video_id {
            let meta = addons.isEmpty
                ? nil
                : try? await session.services.metas.meta(
                    type: library.type, id: library._id, addons: addons
                )
            if let meta {
                guard let video = meta.sortedVideos.first(where: { $0.id == videoID }) else {
                    return nil
                }
                if requireReleased, !isReleased(video) { return nil }
                item.premiereDate = video.released ?? item.premiereDate
                if let title = video.title, !title.isEmpty { item.name = title }
                if let thumb = video.thumbnail, !thumb.isEmpty {
                    item.imageTags = (item.imageTags ?? [:]).merging(["primary": thumb]) { _, new in new }
                }
            } else if requireReleased, let previous, !isReleased(previous) {
                // Meta indisponible : garder le verdict air date du dernier enrichissement.
                return nil
            }
            // Réutilise l’art du snapshot Home si déjà affichable (évite re-TMDB à chaque retour).
            if let previous, Self.hasDisplayArt(previous), !isWeakName(previous.name, id: library._id) {
                item.imageTags = previous.imageTags ?? item.imageTags
                item.backdropImageTags = previous.backdropImageTags ?? item.backdropImageTags
                if item.premiereDate == nil { item.premiereDate = previous.premiereDate }
                if let name = previous.name, !name.isEmpty { item.name = name }
                return item
            }
            let tmdb = await session.services.tmdb.enrich(
                stremioID: library._id, type: library.type
            )
            if meta != nil || tmdb != nil {
                applySeriesArtwork(meta: meta, tmdb: tmdb, library: library, to: &item)
            }
            return item
        }
        // Film (ou série sans video_id) — art TMDB.
        if let previous, Self.hasDisplayArt(previous), !isWeakName(previous.name, id: library._id) {
            item.imageTags = previous.imageTags ?? item.imageTags
            item.backdropImageTags = previous.backdropImageTags ?? item.backdropImageTags
            if let name = previous.name, !name.isEmpty { item.name = name }
            return item
        }
        let tmdb = await session.services.tmdb.enrich(
            stremioID: library._id, type: library.type
        )
        if let logo = tmdb?.logoURL?.absoluteString {
            item.imageTags = (item.imageTags ?? [:]).merging(["logo": logo]) { _, new in new }
        }
        if let backdrop = tmdb?.backdropURL?.absoluteString {
            item.backdropImageTags = [backdrop]
        }
        return item
    }

    /// Épisode déjà diffusé, ou sans date de sortie connue (on ne bloque pas).
    /// Accepte ISO complet et jour seul (`YYYY-MM-DD`, fréquent chez Cinemeta).
    static func isReleased(_ video: StremioVideo, now: Date = Date()) -> Bool {
        guard let airs = calendarDate(video.released) else { return true }
        return airs <= now
    }

    /// Idem pour une carte Home (premiereDate posée à l’enrichissement).
    static func isReleased(_ item: Item, now: Date = Date()) -> Bool {
        guard let airs = airDate(item) else { return true }
        return airs <= now
    }

    /// Date de diffusion calendaire (ISO ou jour seul), si connue.
    static func airDate(_ item: Item) -> Date? {
        calendarDate(item.premiereDate)
    }

    private static func hasDisplayArt(_ item: Item) -> Bool {
        item.tag("Primary") != nil
            || item.tag("Logo") != nil
            || !(item.backdropImageTags?.isEmpty ?? true)
    }

    /// Affiche film / série (pas l’épisode en cours) pour la bibliothèque / favoris.
    static func asBoardItem(
        _ library: LibraryItem,
        meta: StremioMeta? = nil,
        tmdb: TMDBDisplay? = nil
    ) -> Item {
        var item: Item
        if let meta {
            item = meta.asItem(tmdb: tmdb)
            item.id = library._id
        } else {
            item = Item(
                id: library._id,
                name: tmdb?.title ?? library.name,
                type: library.type == "series" ? "Series" : "Movie"
            )
            if let poster = tmdb?.posterURL?.absoluteString ?? library.poster, !poster.isEmpty {
                item.imageTags = ["primary": poster]
            }
            if let backdrop = tmdb?.backdropURL?.absoluteString {
                item.backdropImageTags = [backdrop]
            }
            if let logo = tmdb?.logoURL?.absoluteString {
                item.imageTags = (item.imageTags ?? [:]).merging(["logo": logo]) { _, new in new }
            }
            if let year = tmdb?.year {
                item.productionYear = year
            }
            if let rating = tmdb?.rating, rating > 0 {
                item.communityRating = rating
            }
        }
        if isWeakName(item.name, id: library._id) {
            item.name = tmdb?.title ?? meta?.name ?? library.name
        }
        applyLibraryState(library, to: &item, sharedId: library._id)
        // Affiche bibliothèque / TMDB / meta : ne pas laisser un poster cloud vide écraser une URL déjà posée.
        if item.tag("Primary") == nil, let poster = library.poster, !poster.isEmpty {
            item.imageTags = (item.imageTags ?? [:]).merging(["primary": poster]) { _, new in new }
        }
        return item
    }

    /// Titre = id IMDb ou affiche absente → à enrichir via meta / TMDB.
    static func needsDisplayHeal(_ library: LibraryItem) -> Bool {
        isWeakName(library.name, id: library._id)
            || library.poster?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false
    }

    /// Enrichit les cartes bibliothèque (titre + poster) et soigne le cache local si besoin.
    /// Heal en batches parallèles (comme Continue / Next Up) — skip si art + titre OK.
    @MainActor
    static func enrichBoard(
        _ libraries: [LibraryItem],
        session: Session,
        concurrency: Int = 4
    ) async -> [Item] {
        let addons = session.services.installed
        var healed: [LibraryItem] = []
        var items = Array(repeating: Item?.none, count: libraries.count)
        let limit = max(1, concurrency)
        var index = 0

        while index < libraries.count {
            let end = min(index + limit, libraries.count)
            let batch = Array(libraries[index..<end])
            let base = index
            await withTaskGroup(of: (Int, Item, LibraryItem?).self) { group in
                for (offset, library) in batch.enumerated() {
                    group.addTask { @MainActor in
                        guard needsDisplayHeal(library) else {
                            return (base + offset, asBoardItem(library), nil)
                        }
                        let meta = addons.isEmpty
                            ? nil
                            : try? await session.services.metas.meta(
                                type: library.type, id: library._id, addons: addons
                            )
                        let tmdb = await session.services.tmdb.enrich(
                            stremioID: library._id, type: library.type
                        )
                        let item = asBoardItem(library, meta: meta, tmdb: tmdb)
                        var updated = library
                        if let name = item.name, !isWeakName(name, id: library._id) {
                            updated.name = name
                        }
                        if let poster = item.tag("Primary"), !poster.isEmpty {
                            updated.poster = poster
                        }
                        var heal: LibraryItem?
                        if updated.name != library.name || updated.poster != library.poster {
                            updated._mtime = FlexibleDate(Date())
                            heal = updated
                        }
                        return (base + offset, item, heal)
                    }
                }
                for await (at, item, heal) in group {
                    items[at] = item
                    if let heal { healed.append(heal) }
                }
            }
            index = end
        }

        if !healed.isEmpty {
            try? await session.services.library.push(healed)
        }
        return items.compactMap { $0 }
    }

    /// Épisodes et films de la bibliothèque dont la date de sortie tombe entre `from` et `until`
    /// Calendrier Stremio : shows suivis + watchlist.
    @MainActor
    static func airingItems(
        from: Date,
        until: Date,
        session: Session
    ) async -> [Item] {
        _ = try? await session.services.library.pull(force: false)
        let board = session.services.library.libraryBoard()
        guard !board.isEmpty else { return [] }

        let addons = session.services.installed
        var collected: [Item] = []
        collected.reserveCapacity(64)
        var index = 0
        let concurrency = 3

        while index < board.count {
            let batch = Array(board[index..<min(index + concurrency, board.count)])
            index += batch.count
            let batchItems: [Item] = await withTaskGroup(of: [Item].self) { group in
                for library in batch {
                    group.addTask { @MainActor in
                        await airingForLibrary(
                            library,
                            from: from,
                            until: until,
                            session: session,
                            addons: addons
                        )
                    }
                }
                var all: [Item] = []
                for await items in group {
                    all.append(contentsOf: items)
                }
                return all
            }
            collected.append(contentsOf: batchItems)
        }

        return collected.sorted {
            (parseDate($0.premiereDate) ?? .distantPast) < (parseDate($1.premiereDate) ?? .distantPast)
        }
    }

    /// Applique vu / progression / cœur depuis le cache bibliothèque Stremio.
    /// `episodeIDsBySeries` : ids vidéo meta pour distinguer série terminée vs en cours.
    static func decorate(
        _ item: Item,
        using library: LiveLibrarySyncService,
        episodeIDsBySeries: [String: [String]] = [:]
    ) -> Item {
        var item = item
        let key = item.isEpisode
            ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
            : item.stremioID
        guard let row = library.item(
            matching: [key, item.stremioID],
            nameHint: item.seriesName ?? item.name
        ) else { return item }
        let episodeIDs = episodeIDsBySeries[row._id]
            ?? episodeIDsBySeries[key]
            ?? episodeIDsBySeries[item.stremioID]
        applyLibraryState(row, to: &item, sharedId: item.stremioID, episodeIDs: episodeIDs)
        return item
    }

    static func decorate(
        _ items: [Item],
        using library: LiveLibrarySyncService,
        episodeIDsBySeries: [String: [String]] = [:]
    ) -> [Item] {
        items.map { decorate($0, using: library, episodeIDsBySeries: episodeIDsBySeries) }
    }

    /// Meta → ids vidéo pour les séries bibliothèque (badges accueil).
    @MainActor
    static func episodeIDsBySeries(
        ids: [String],
        session: Session,
        concurrency: Int = 4
    ) async -> [String: [String]] {
        let unique = Array(Set(ids.filter { !$0.isEmpty }))
        let addons = session.services.installed
        guard !unique.isEmpty, !addons.isEmpty else { return [:] }

        var result: [String: [String]] = [:]
        result.reserveCapacity(unique.count * 2)
        var next = 0
        var running = 0
        await withTaskGroup(of: (keys: [String], vids: [String])?.self) { group in
            while next < unique.count || running > 0 {
                while running < concurrency, next < unique.count {
                    let id = unique[next]
                    next += 1
                    running += 1
                    group.addTask {
                        guard let meta = try? await session.services.metas.meta(
                            type: "series", id: id, addons: addons
                        ) else { return nil }
                        let vids = meta.sortedVideos.map(\.id)
                        guard !vids.isEmpty else { return nil }
                        var keys = [id, meta.id]
                        if let imdb = meta.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !imdb.isEmpty {
                            keys.append(imdb)
                        }
                        return (keys, vids)
                    }
                }
                if let finished = await group.next() {
                    running -= 1
                    if let finished {
                        for key in finished.keys { result[key] = finished.vids }
                    }
                }
            }
        }
        return result
    }

    /// Série entièrement vue : bitfield alignée (+ épisode courant terminé si bitfield en retard).
    /// La saison 0 (spéciaux) est ignorée.
    static func isSeriesFullyWatched(library: LibraryItem, episodeIDs: [String]) -> Bool {
        let flags = seriesRegularEpisodeFlags(library: library, episodeIDs: episodeIDs)
        guard !flags.isEmpty else { return false }
        return flags.allSatisfy { $0 }
    }

    /// Épisodes encore non vus (hors saison 0).
    static func unplayedEpisodeCount(library: LibraryItem, episodeIDs: [String]) -> Int {
        seriesRegularEpisodeFlags(library: library, episodeIDs: episodeIDs).filter { !$0 }.count
    }

    /// Flags des épisodes « réguliers » uniquement (saison ≠ 0). Realign sur la liste complète.
    private static func seriesRegularEpisodeFlags(library: LibraryItem, episodeIDs: [String]) -> [Bool] {
        let all = seriesEpisodeFlags(library: library, episodeIDs: episodeIDs)
        return zip(episodeIDs, all).compactMap { id, watched in
            isSeasonZeroEpisode(id) ? nil : watched
        }
    }

    private static func isSeasonZeroEpisode(_ videoID: String) -> Bool {
        WatchedBitfield.seasonEpisode(from: videoID)?.season == 0
    }

    private static func seriesEpisodeFlags(library: LibraryItem, episodeIDs: [String]) -> [Bool] {
        var flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(library.state.watched),
            episodeIDs: episodeIDs
        )
        if let videoID = library.state.video_id,
           library.state.isWatched,
           let idx = WatchedBitfield.resolveAnchorIndex(videoID, in: episodeIDs),
           idx < flags.count {
            flags[idx] = true
        }
        return flags
    }

    /// Épisodes d’une saison avec `state.watched` (bitfield) + progression de l’épisode en cours.
    static func episodes(
        from meta: StremioMeta,
        season: Int,
        library: LibraryItem?
    ) -> [Item] {
        let videos = meta.sortedVideos
        let flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(library?.state.watched),
            episodeIDs: videos.map(\.id)
        )
        return videos.enumerated().compactMap { index, video in
            guard video.season == season else { return nil }
            return episodeItem(video, series: meta, index: index, flags: flags, library: library)
        }
    }

    /// Tous les épisodes de la saison sont cochés dans la bitfield (saison non vide).
    static func isSeasonFullyWatched(
        from meta: StremioMeta,
        season: Int,
        library: LibraryItem?
    ) -> Bool {
        let videos = meta.sortedVideos
        let indices = videos.indices.filter { videos[$0].season == season }
        guard !indices.isEmpty else { return false }
        let flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(library?.state.watched),
            episodeIDs: videos.map(\.id)
        )
        return indices.allSatisfy { $0 < flags.count && flags[$0] }
    }

    /// Prochain épisode (EngloB `StremioNextUp.pickNext`) : ignore la saison 0,
    /// préfère un épisode en cours, sinon le suivant après le dernier terminé,
    /// sinon le premier non vu. Avec `requireReleased`, ignore les épisodes futurs.
    static func nextUpEpisode(
        from meta: StremioMeta,
        library: LibraryItem?,
        requireReleased: Bool = true
    ) -> Item? {
        let stamped = stampedEpisodes(from: meta, library: library)
        guard let next = pickNext(from: stamped), next.userData?.played != true else {
            return nil
        }
        if requireReleased, !isReleased(next) { return nil }
        return next
    }

    /// EngloB `StremioNextUp.pickNext`.
    static func pickNext(from episodes: [Item]) -> Item? {
        // Saison 0 jamais en Up Next ; saison absente = saison numérotée (?? 1).
        let pool = episodes.filter { ($0.parentIndexNumber ?? 1) != 0 }
        guard !pool.isEmpty else { return nil }

        let inProgress = pool.filter(isInProgress)
        if let resume = mostRecentlyPlayed(in: inProgress) ?? inProgress.first {
            return resume
        }

        let played = pool.filter { $0.userData?.played == true }
        if let latest = mostRecentlyPlayed(in: played),
           let index = pool.firstIndex(where: { $0.id == latest.id }),
           let following = pool[pool.index(after: index)...].first(where: { $0.userData?.played != true }) {
            return following
        }

        return pool.first(where: { $0.userData?.played != true })
    }

    // MARK: - Private

    @MainActor
    private static func airingForLibrary(
        _ library: LibraryItem,
        from: Date,
        until: Date,
        session: Session,
        addons: [InstalledAddon]
    ) async -> [Item] {
        let meta = addons.isEmpty
            ? nil
            : try? await session.services.metas.meta(
                type: library.type, id: library._id, addons: addons
            )

        if library.type == "series" {
            guard let meta else { return [] }
            let videos = meta.sortedVideos
            let flags = WatchedBitfield.realign(
                parsed: WatchedBitfield.parse(library.state.watched),
                episodeIDs: videos.map(\.id)
            )
            return videos.enumerated().compactMap { index, video in
                guard let airs = calendarDate(video.released),
                      airs >= from, airs < until
                else { return nil }
                return episodeItem(video, series: meta, index: index, flags: flags, library: library)
            }
        }

        if library.type == "movie" {
            let releaseText = meta?.releaseInfo
            guard let airs = calendarDate(releaseText),
                  airs >= from, airs < until
            else { return [] }
            let tmdb = await session.services.tmdb.enrich(
                stremioID: library._id, type: library.type
            )
            var item = meta?.asItem(tmdb: tmdb) ?? asBoardItem(library, meta: meta, tmdb: tmdb)
            item.premiereDate = releaseText ?? StremioISO8601.string(from: airs)
            applyLibraryState(library, to: &item, sharedId: library._id)
            return [item]
        }

        return []
    }

    /// Date de calendrier depuis une chaîne Stremio (ISO, date seule, ou année seule ignorée).
    private static func calendarDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let date = parseDate(trimmed) { return date }
        let dayOnly = ISO8601DateFormatter()
        dayOnly.formatOptions = [.withFullDate]
        if let date = dayOnly.date(from: String(trimmed.prefix(10))) { return date }
        // Année seule (« 2024 ») : pas de jour précis → hors calendrier.
        return nil
    }

    /// EngloB `StremioNextUp.seriesCandidates` adapté à `libraryItem` :
    /// séries avec au moins un épisode terminé (historique played), hors resumable.
    private static func seriesCandidates(
        from items: [LibraryItem],
        resumableSeriesIDs: Set<String>
    ) -> [LibraryItem] {
        items
            .filter { !$0.removed && $0.type == "series" }
            .filter { hasPlayedHistory($0) }
            .filter { !resumableSeriesIDs.contains($0._id) }
            .sorted {
                ($0.state.lastWatched?.date ?? $0._mtime.date) > ($1.state.lastWatched?.date ?? $1._mtime.date)
            }
    }

    /// Équivalent EngloB `playedHistory` / `played == true` sur une ligne série.
    private static func hasPlayedHistory(_ library: LibraryItem) -> Bool {
        if library.state.timesWatched > 0 || library.state.flaggedWatched > 0 { return true }
        if library.state.video_id != nil, library.state.isWatched { return true }
        if let parsed = WatchedBitfield.parse(library.state.watched), parsed.bits.contains(true) {
            return true
        }
        return false
    }

    @MainActor
    private static func resolveNextUp(
        candidate: LibraryItem,
        session: Session,
        addons: [InstalledAddon],
        requireReleased: Bool
    ) async -> Item? {
        let meta = addons.isEmpty
            ? nil
            : try? await session.services.metas.meta(
                type: candidate.type, id: candidate._id, addons: addons
            )
        guard let meta,
              let next = nextUpEpisode(
                from: meta,
                library: candidate,
                requireReleased: requireReleased
              )
        else { return nil }

        let tmdb = await session.services.tmdb.enrich(
            stremioID: candidate._id, type: candidate.type
        )
        var item = next
        applySeriesArtwork(meta: meta, tmdb: tmdb, library: candidate, to: &item)
        // Stamp série → tri Home (EngloB `lastPlayedAt` candidat).
        if item.userData?.lastPlayedDate == nil {
            let when = candidate.state.lastWatched?.date ?? candidate._mtime.date
            var data = item.userData ?? UserData()
            data.lastPlayedDate = StremioISO8601.string(from: when)
            item.userData = data
        }
        return item
    }

    private static func stampedEpisodes(from meta: StremioMeta, library: LibraryItem?) -> [Item] {
        let videos = meta.sortedVideos
        let flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(library?.state.watched),
            episodeIDs: videos.map(\.id)
        )
        return videos.enumerated().map { index, video in
            episodeItem(video, series: meta, index: index, flags: flags, library: library)
        }
    }

    /// EngloB `isInProgress` (`playedPercentage` chez nous = 0…100).
    private static func isInProgress(_ item: Item) -> Bool {
        guard item.userData?.played != true else { return false }
        if let percentage = item.userData?.playedPercentage, percentage > 0, percentage < 100 {
            return true
        }
        if let ticks = item.userData?.playbackPositionTicks, ticks > 0 {
            return true
        }
        return false
    }

    private static func mostRecentlyPlayed(in items: [Item]) -> Item? {
        items
            .compactMap { item -> (Item, Date)? in
                guard let date = parseDate(item.userData?.lastPlayedDate) else { return nil }
                return (item, date)
            }
            .max { $0.1 < $1.1 }?
            .0
    }

    private static func applySeriesArtwork(
        meta: StremioMeta?,
        tmdb: TMDBDisplay?,
        library: LibraryItem,
        to item: inout Item
    ) {
        if let name = tmdb?.title ?? meta?.name, !isWeakName(name, id: library._id) {
            item.seriesName = name
        }
        if let logo = tmdb?.logoURL?.absoluteString {
            item.imageTags = (item.imageTags ?? [:]).merging(["logo": logo]) { _, new in new }
        }
        if let backdrop = tmdb?.backdropURL?.absoluteString ?? meta?.background {
            item.backdropImageTags = [backdrop]
            item.parentBackdropImageTags = [backdrop]
        }
        if item.tag("Primary") == nil {
            if let poster = tmdb?.posterURL?.absoluteString ?? meta?.poster ?? library.poster {
                item.imageTags = (item.imageTags ?? [:]).merging(["primary": poster]) { _, new in new }
            }
        }
    }

    private static func episodeItem(
        _ video: StremioVideo,
        series: StremioMeta,
        index: Int,
        flags: [Bool],
        library: LibraryItem?
    ) -> Item {
        var episode = video.asEpisode(series: series)
        var data = UserData()
        // Source de vérité fiche : bitfield `state.watched` (pas flaggedWatched série).
        var played = index < flags.count && flags[index]
        if let library, library.state.video_id == video.id {
            // Épisode courant terminé (seuil / flag) — complète la bitfield si pas encore sync.
            if library.state.isWatched { played = true }
            if library.state.timeOffset > 0, !played {
                data.playbackPositionTicks = Int64(library.state.timeOffset) * 10_000
                if library.state.duration > 0 {
                    data.playedPercentage =
                        Double(library.state.timeOffset) / Double(library.state.duration) * 100
                }
            }
            // Date de lecture série → `mostRecentlyPlayed` (EngloB stamp watch store).
            if let when = library.state.lastWatched {
                data.lastPlayedDate = StremioISO8601.string(from: when.date)
            }
        }
        data.played = played
        episode.userData = data
        return episode
    }

    private static func applyLibraryState(
        _ library: LibraryItem,
        to item: inout Item,
        sharedId: String,
        episodeIDs: [String]? = nil
    ) {
        if item.tag("Primary") == nil, let poster = library.poster, !poster.isEmpty {
            item.imageTags = ["primary": poster]
        }
        let ticks = Int64(library.state.timeOffset * 10_000)
        let durationTicks = Int64(library.state.duration * 10_000)
        let lastPlayed = library.state.lastWatched.map { StremioISO8601.string(from: $0.date) }
        let isSeriesLibrary = library.type.caseInsensitiveCompare("series") == .orderedSame

        // Affiche série : « vu » = tous les épisodes, pas l’épisode courant.
        if item.isSeries || (isSeriesLibrary && !item.isEpisode && !item.isMovie) {
            let ids = episodeIDs ?? []
            let history = hasPlayedHistory(library)
            let fully = !ids.isEmpty && isSeriesFullyWatched(library: library, episodeIDs: ids)
            let midEpisode = !fully
                && library.state.duration > 0
                && library.state.timeOffset > 0
                && !library.state.isWatched
            let pct: Double? = midEpisode
                ? Double(library.state.timeOffset) / Double(library.state.duration) * 100
                : nil
            let unplayed: Int? = {
                guard !fully, !ids.isEmpty else { return nil }
                let left = unplayedEpisodeCount(library: library, episodeIDs: ids)
                return left > 0 ? left : nil
            }()
            item.userData = UserData(
                playbackPositionTicks: midEpisode && ticks > 0 ? ticks : nil,
                playedPercentage: pct,
                played: fully,
                isFavorite: !library.removed,
                unplayedItemCount: unplayed,
                // Badge « en cours » uniquement s’il y a un vrai historique (pas simple favori).
                lastPlayedDate: history ? lastPlayed : nil
            )
        } else {
            let pct: Double? = library.state.duration > 0
                ? Double(library.state.timeOffset) / Double(library.state.duration) * 100
                : nil
            item.userData = UserData(
                playbackPositionTicks: ticks > 0 ? ticks : nil,
                playedPercentage: pct,
                played: library.state.isWatched,
                isFavorite: !library.removed,
                lastPlayedDate: lastPlayed
            )
        }
        if durationTicks > 0 { item.runTimeTicks = durationTicks }
        item.aiostreams = ItemExtension(sharedId: sharedId)
        item.locationType = "File"
    }

    private static func bestName(new: String?, existing: String?, id: String) -> String {
        if let new, !isWeakName(new, id: id) { return new }
        if let existing, !isWeakName(existing, id: id) { return existing }
        return new ?? existing ?? id
    }

    private static func isWeakName(_ name: String?, id: String) -> Bool {
        guard let name else { return true }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == id
    }

    // MARK: - Diagnostic réimport

    /// Après un pull forcé : inventaire + détail série/épisode (bitfield ↔ meta), erreurs en `warn`.
    /// `log(message, warn)` — utilisé par Réglages → Effacer puis réimporter.
    @MainActor
    static func logWatchedImportDiagnostics(
        items: [LibraryItem],
        session: Session,
        concurrency: Int = 3,
        log: @escaping (String, Bool) -> Void
    ) async {
        let films = items.filter { $0.type.caseInsensitiveCompare("movie") == .orderedSame }
        let series = items.filter { $0.type.caseInsensitiveCompare("series") == .orderedSame }
        let other = items.count - films.count - series.count
        let withBitfield = items.filter {
            let raw = $0.state.watched?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !raw.isEmpty
        }.count
        log(
            "inventaire — \(items.count) entrées (\(films.count) films, \(series.count) séries\(other > 0 ? ", \(other) autres" : "")), \(withBitfield) avec state.watched",
            false
        )

        for film in films where hasWatchedSignal(film) {
            let st = film.state
            let mark = st.isWatched ? "VU" : "—"
            log(
                "film  \(film._id)  \(film.name)  flagged=\(st.flaggedWatched) times=\(st.timesWatched) offset=\(st.timeOffset)/\(st.duration)  → \(mark)",
                false
            )
        }

        let interesting = series.filter { hasWatchedSignal($0) || hasWatchedRaw($0) }
        log("diagnostic séries — \(interesting.count)/\(series.count) avec historique vu / bitfield", false)
        guard !interesting.isEmpty else { return }

        let addons = session.services.installed
        if addons.isEmpty {
            log("ERREUR addons vides — impossible de résoudre les épisodes (meta)", true)
        }

        let limit = max(1, concurrency)
        var index = 0
        var warnCount = 0
        var alignedTotal = 0

        while index < interesting.count {
            let end = min(index + limit, interesting.count)
            let batch = Array(interesting[index..<end])
            await withTaskGroup(of: SeriesDiag.self) { group in
                for library in batch {
                    group.addTask { @MainActor in
                        await diagnoseSeries(library, session: session, addons: addons)
                    }
                }
                for await diag in group {
                    emitSeriesDiag(diag, log: log)
                    warnCount += diag.warnings
                    alignedTotal += diag.alignedWatched
                }
            }
            index = end
        }

        log(
            "fin diagnostic — \(alignedTotal) épisode(s) VU aligné(s), \(warnCount) alerte(s)",
            warnCount > 0
        )
    }

    private struct SeriesDiagLine: Sendable {
        var text: String
        var warn: Bool
    }

    private struct SeriesDiag: Sendable {
        var header: String
        var lines: [SeriesDiagLine]
        var warnings: Int
        var alignedWatched: Int
    }

    private static func hasWatchedRaw(_ item: LibraryItem) -> Bool {
        let raw = item.state.watched?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !raw.isEmpty
    }

    private static func hasWatchedSignal(_ item: LibraryItem) -> Bool {
        let st = item.state
        if st.flaggedWatched > 0 || st.timesWatched > 0 || st.timeOffset > 0 { return true }
        if st.isWatched { return true }
        return WatchedBitfield.watchedCount(st.watched) > 0
    }

    @MainActor
    private static func diagnoseSeries(
        _ library: LibraryItem,
        session: Session,
        addons: [InstalledAddon]
    ) async -> SeriesDiag {
        let raw = library.state.watched?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let parsed = WatchedBitfield.parse(library.state.watched)
        let rawBits = parsed.map { $0.bits.reduce(0) { $0 + ($1 ? 1 : 0) } } ?? 0
        var header =
            "série  \(library._id)  \(library.name)  flagged=\(library.state.flaggedWatched) times=\(library.state.timesWatched)"
        if let video = library.state.video_id, !video.isEmpty {
            header += "  video_id=\(video)"
        }
        if raw.isEmpty {
            header += "  bitfield=absente"
        } else if let parsed {
            header += "  bitfield=ok bitsBruts=\(rawBits) ancre=\(parsed.anchorVideoID) len=\(parsed.anchorLength)"
        } else {
            header += "  bitfield=ILLISIBLE (\(min(raw.count, 48)) car.)"
        }

        var lines: [SeriesDiagLine] = []
        var warnings = 0
        var alignedWatched = 0

        func line(_ text: String, warn: Bool = false) {
            lines.append(SeriesDiagLine(text: text, warn: warn))
            if warn { warnings += 1 }
        }

        if !raw.isEmpty && parsed == nil {
            line("  ERREUR parse bitfield — chaîne présente mais non décodable", warn: true)
        }

        if addons.isEmpty {
            line("  ERREUR meta impossible (aucun addon)", warn: true)
            return SeriesDiag(header: header, lines: lines, warnings: warnings, alignedWatched: 0)
        }

        let meta: StremioMeta
        do {
            meta = try await session.services.metas.meta(
                type: library.type.isEmpty ? "series" : library.type,
                id: library._id,
                addons: addons
            )
        } catch {
            line("  ERREUR meta: \(error.localizedDescription)", warn: true)
            return SeriesDiag(header: header, lines: lines, warnings: warnings, alignedWatched: 0)
        }

        let videos = meta.sortedVideos
        let episodeIDs = videos.map(\.id)
        line("  meta OK — \(videos.count) épisode(s) id=\(meta.id)")

        if let parsed {
            if WatchedBitfield.resolveAnchorIndex(parsed.anchorVideoID, in: episodeIDs) == nil {
                line(
                    "  ERREUR ancre introuvable dans meta: \(parsed.anchorVideoID) → realign = 0 VU",
                    warn: true
                )
            }
        } else if raw.isEmpty, library.state.flaggedWatched > 0 || library.state.timesWatched > 0 {
            line(
                "  ALERTE historique série sans bitfield — les coches épisode resteront vides",
                warn: true
            )
        }

        let flags = WatchedBitfield.realign(parsed: parsed, episodeIDs: episodeIDs)
        var bySeason: [Int: (vu: Int, total: Int)] = [:]
        for (index, video) in videos.enumerated() {
            let season = video.season ?? 0
            var bucket = bySeason[season] ?? (0, 0)
            bucket.total += 1
            var played = index < flags.count && flags[index]
            if library.state.video_id == video.id, library.state.isWatched {
                played = true
            }
            if played {
                bucket.vu += 1
                alignedWatched += 1
                let s = video.season.map(String.init) ?? "?"
                let e = video.episode.map(String.init) ?? "?"
                let title = (video.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let suffix = title.isEmpty ? "" : "  \(title)"
                line("  S\(s)E\(e)  \(video.id)\(suffix)  VU")
            }
            bySeason[season] = bucket
        }

        if rawBits > 0, alignedWatched == 0 {
            line(
                "  ERREUR \(rawBits) bit(s) brut(s) mais 0 épisode VU après realign (meta/ancre/offset)",
                warn: true
            )
        }

        let seasonSummary = bySeason.keys.sorted().map { s in
            let b = bySeason[s]!
            return "S\(s)=\(b.vu)/\(b.total)"
        }.joined(separator: " ")
        if !seasonSummary.isEmpty {
            line("  résumé saisons: \(seasonSummary)  total VU=\(alignedWatched)/\(videos.count)")
        }

        return SeriesDiag(
            header: header,
            lines: lines,
            warnings: warnings,
            alignedWatched: alignedWatched
        )
    }

    private static func emitSeriesDiag(
        _ diag: SeriesDiag,
        log: (String, Bool) -> Void
    ) {
        log(diag.header, diag.warnings > 0 && diag.alignedWatched == 0)
        for line in diag.lines {
            log(line.text, line.warn)
        }
    }
}
