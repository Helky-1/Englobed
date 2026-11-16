import Foundation
import StremioKit

enum StremioLibraryBridge {
    /// Construit / met à jour une ligne `libraryItem` à partir de la lecture en cours.
    /// Conserve le titre / poster existants quand l’item joué est incomplet (évite les `tt…` sans affiche).
    static func item(
        from playable: Item,
        positionSeconds: Double,
        durationSeconds: Double,
        existing: LibraryItem?
    ) -> LibraryItem {
        let now = FlexibleDate(Date())
        let isSeries = playable.isEpisode || playable.isSeries
        let seriesID = playable.isEpisode
            ? (playable.seriesId ?? StremioMeta.seriesID(fromEpisodeID: playable.stremioID))
            : playable.stremioID
        let type = isSeries ? "series" : "movie"
        let id = seriesID

        var state = existing?.state ?? LibraryState()
        let durationMs = UInt64(max(0, durationSeconds * 1000))
        var offsetMs = UInt64(max(0, positionSeconds * 1000))
        let watched = durationMs > 0 && Double(offsetMs) >= Double(durationMs) * LibraryState.watchedThreshold
        if watched {
            offsetMs = durationMs
            if state.flaggedWatched == 0 {
                state.flaggedWatched = 1
                if state.timesWatched == 0 { state.timesWatched = 1 }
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
        applyLibraryState(library, to: &item, sharedId: library.state.video_id ?? library._id)
        return item
    }

    /// Up Next Stremio (EngloB `StremioNextUp`) : prochain épisode non vu par série
    /// déjà regardée, en excluant les séries déjà dans Reprendre la lecture.
    @MainActor
    static func buildNextUp(
        library: LiveLibrarySyncService,
        session: Session,
        limit: Int = 24
    ) async -> [Item] {
        guard limit > 0 else { return [] }
        let resumableIDs = Set(
            library.continueWatching()
                .filter { $0.type == "series" }
                .map(\._id)
        )
        let candidates = library.libraryBoard()
            .filter { !$0.removed && $0.type == "series" }
            .filter { hasPlayEvidence($0) }
            .filter { !resumableIDs.contains($0._id) }
            .sorted {
                ($0.state.lastWatched?.date ?? $0._mtime.date) > ($1.state.lastWatched?.date ?? $1._mtime.date)
            }
        guard !candidates.isEmpty else { return [] }

        let addons = session.services.installed
        var results: [Item] = []
        results.reserveCapacity(min(limit, candidates.count))
        var seenEpisodeIDs = Set<String>()

        for candidate in candidates {
            guard results.count < limit else { break }
            let meta = addons.isEmpty
                ? nil
                : try? await session.services.metas.meta(
                    type: candidate.type, id: candidate._id, addons: addons
                )
            guard let meta,
                  let next = nextUpEpisode(from: meta, library: candidate),
                  next.userData?.played != true
            else { continue }
            guard seenEpisodeIDs.insert(next.id).inserted else { continue }

            let tmdb = await session.services.tmdb.enrich(
                stremioID: candidate._id, type: candidate.type
            )
            var item = next
            applySeriesArtwork(meta: meta, tmdb: tmdb, library: candidate, to: &item)
            if item.userData?.lastPlayedDate == nil {
                let when = candidate.state.lastWatched?.date ?? candidate._mtime.date
                var data = item.userData ?? UserData()
                data.lastPlayedDate = StremioISO8601.string(from: when)
                item.userData = data
            }
            results.append(item)
        }
        return results
    }

    /// Enrichit Reprendre la lecture : backdrop / logo série (cartes Logo & Artwork).
    @MainActor
    static func enrichContinueItems(
        _ libraries: [LibraryItem],
        session: Session
    ) async -> [Item] {
        let addons = session.services.installed
        var items: [Item] = []
        items.reserveCapacity(libraries.count)
        for library in libraries {
            var item = asContinueItem(library)
            if library.type == "series" {
                let meta = addons.isEmpty
                    ? nil
                    : try? await session.services.metas.meta(
                        type: library.type, id: library._id, addons: addons
                    )
                let tmdb = await session.services.tmdb.enrich(
                    stremioID: library._id, type: library.type
                )
                if let meta {
                    applySeriesArtwork(meta: meta, tmdb: tmdb, library: library, to: &item)
                    // Prefer the episode still title from meta when we only had the series name.
                    if let videoID = library.state.video_id,
                       let video = meta.sortedVideos.first(where: { $0.id == videoID }),
                       let title = video.title, !title.isEmpty {
                        item.name = title
                    }
                } else if let tmdb {
                    applySeriesArtwork(meta: nil, tmdb: tmdb, library: library, to: &item)
                }
            } else {
                let tmdb = await session.services.tmdb.enrich(
                    stremioID: library._id, type: library.type
                )
                if let logo = tmdb?.logoURL?.absoluteString {
                    item.imageTags = (item.imageTags ?? [:]).merging(["logo": logo]) { _, new in new }
                }
                if let backdrop = tmdb?.backdropURL?.absoluteString {
                    item.backdropImageTags = [backdrop]
                }
            }
            items.append(item)
        }
        return items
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
    @MainActor
    static func enrichBoard(
        _ libraries: [LibraryItem],
        session: Session
    ) async -> [Item] {
        let addons = session.services.installed
        var healed: [LibraryItem] = []
        var items: [Item] = []
        items.reserveCapacity(libraries.count)

        for library in libraries {
            guard needsDisplayHeal(library) else {
                items.append(asBoardItem(library))
                continue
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
            items.append(item)

            var updated = library
            if let name = item.name, !isWeakName(name, id: library._id) {
                updated.name = name
            }
            if let poster = item.tag("Primary"), !poster.isEmpty {
                updated.poster = poster
            }
            if updated.name != library.name || updated.poster != library.poster {
                updated._mtime = FlexibleDate(Date())
                healed.append(updated)
            }
        }

        if !healed.isEmpty {
            try? await session.services.library.push(healed)
        }
        return items
    }

    /// Applique vu / progression / cœur depuis le cache bibliothèque Stremio.
    static func decorate(_ item: Item, using library: LiveLibrarySyncService) -> Item {
        var item = item
        let key = item.isEpisode
            ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
            : item.stremioID
        guard let row = library.item(id: key) ?? library.item(id: item.stremioID) else { return item }
        applyLibraryState(row, to: &item, sharedId: item.stremioID)
        return item
    }

    static func decorate(_ items: [Item], using library: LiveLibrarySyncService) -> [Item] {
        items.map { decorate($0, using: library) }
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

    /// Prochain épisode à lire en ignorant la saison 0 / les spéciaux :
    /// reprend `video_id` s’il n’est pas terminé, sinon premier non vu (bitfield), sinon S1E1.
    static func nextUpEpisode(from meta: StremioMeta, library: LibraryItem?) -> Item? {
        let videos = meta.sortedVideos
        let regular = videos.enumerated().filter { ($0.element.season ?? 0) > 0 }
        guard !regular.isEmpty else { return nil }

        let ids = videos.map(\.id)
        let parsed = WatchedBitfield.parse(library?.state.watched)
        let flags = WatchedBitfield.realign(parsed: parsed, episodeIDs: ids)

        if let library, let videoID = library.state.video_id,
           let hit = regular.first(where: { $0.element.id == videoID }),
           !library.state.isWatched {
            return episodeItem(hit.element, series: meta, index: hit.offset, flags: flags, library: library)
        }

        if parsed != nil {
            for (index, video) in regular where index >= flags.count || !flags[index] {
                return episodeItem(video, series: meta, index: index, flags: flags, library: library)
            }
            return nil
        }

        if let library, let videoID = library.state.video_id,
           let hit = regular.first(where: { $0.element.id == videoID }) {
            if library.state.isWatched {
                let after = regular.drop(while: { $0.element.id != videoID }).dropFirst()
                if let next = after.first {
                    return episodeItem(next.element, series: meta, index: next.offset, flags: flags, library: nil)
                }
                return nil
            }
            return episodeItem(hit.element, series: meta, index: hit.offset, flags: flags, library: library)
        }

        let first = regular[0]
        return episodeItem(first.element, series: meta, index: first.offset, flags: flags, library: nil)
    }

    // MARK: - Private

    /// Preuve de visionnage (EngloB : historique « played », pas seulement le cœur bibliothèque).
    private static func hasPlayEvidence(_ library: LibraryItem) -> Bool {
        if library.state.lastWatched != nil { return true }
        if library.state.video_id != nil { return true }
        if library.state.timesWatched > 0 || library.state.flaggedWatched > 0 { return true }
        if let watched = library.state.watched, !watched.isEmpty { return true }
        return false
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
        var played = index < flags.count && flags[index]
        if let library, library.state.video_id == video.id {
            if library.state.isWatched { played = true }
            if library.state.timeOffset > 0, !played {
                data.playbackPositionTicks = Int64(library.state.timeOffset) * 10_000
                if library.state.duration > 0 {
                    data.playedPercentage =
                        Double(library.state.timeOffset) / Double(library.state.duration) * 100
                }
            }
        }
        data.played = played
        episode.userData = data
        return episode
    }

    private static func applyLibraryState(_ library: LibraryItem, to item: inout Item, sharedId: String) {
        if item.tag("Primary") == nil, let poster = library.poster, !poster.isEmpty {
            item.imageTags = ["primary": poster]
        }
        let ticks = Int64(library.state.timeOffset * 10_000)
        let durationTicks = Int64(library.state.duration * 10_000)
        let pct: Double? = library.state.duration > 0
            ? Double(library.state.timeOffset) / Double(library.state.duration) * 100
            : nil
        item.userData = UserData(
            playbackPositionTicks: ticks > 0 ? ticks : nil,
            playedPercentage: pct,
            played: library.state.isWatched,
            isFavorite: !library.removed,
            lastPlayedDate: library.state.lastWatched.map { StremioISO8601.string(from: $0.date) }
        )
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
}
