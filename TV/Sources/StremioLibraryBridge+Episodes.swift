import Foundation
import StremioKit
// MARK: - Episodes / series state

extension StremioLibraryBridge {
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
    static func seriesRegularEpisodeFlags(library: LibraryItem, episodeIDs: [String]) -> [Bool] {
        let all = seriesEpisodeFlags(library: library, episodeIDs: episodeIDs)
        return zip(episodeIDs, all).compactMap { id, watched in
            isSeasonZeroEpisode(id) ? nil : watched
        }
    }

    static func isSeasonZeroEpisode(_ videoID: String) -> Bool {
        WatchedBitfield.seasonEpisode(from: videoID)?.season == 0
    }

    static func seriesEpisodeFlags(library: LibraryItem, episodeIDs: [String]) -> [Bool] {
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

    /// Premier épisode régulier (hors saison 0) — cible « Revoir depuis … » (fiche détail uniquement).
    static func firstRegularEpisode(from meta: StremioMeta, library: LibraryItem? = nil) -> Item? {
        stampedEpisodes(from: meta, library: library)
            .first { ($0.parentIndexNumber ?? 1) != 0 }
    }

    /// Prochain épisode non vu pas encore diffusé (ligne d’info fiche, sans changer `nextUp`).
    static func nextUnairedEpisode(
        from meta: StremioMeta,
        library: LibraryItem?,
        now: Date = Date()
    ) -> Item? {
        stampedEpisodes(from: meta, library: library)
            .filter { ($0.parentIndexNumber ?? 1) != 0 }
            .filter { $0.userData?.played != true }
            .first { !isReleased($0, now: now) }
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

    /// Date de calendrier depuis une chaîne Stremio (ISO, date seule, ou année seule ignorée).
    static func calendarDate(_ text: String?) -> Date? {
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
    static func seriesCandidates(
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
    static func hasPlayedHistory(_ library: LibraryItem) -> Bool {
        if library.state.timesWatched > 0 || library.state.flaggedWatched > 0 { return true }
        if library.state.video_id != nil, library.state.isWatched { return true }
        if let parsed = WatchedBitfield.parse(library.state.watched), parsed.bits.contains(true) {
            return true
        }
        return false
    }

    @MainActor
    static func resolveNextUp(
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

    static func stampedEpisodes(from meta: StremioMeta, library: LibraryItem?) -> [Item] {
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
    static func isInProgress(_ item: Item) -> Bool {
        guard item.userData?.played != true else { return false }
        if let percentage = item.userData?.playedPercentage, percentage > 0, percentage < 100 {
            return true
        }
        if let ticks = item.userData?.playbackPositionTicks, ticks > 0 {
            return true
        }
        return false
    }

    static func mostRecentlyPlayed(in items: [Item]) -> Item? {
        items
            .compactMap { item -> (Item, Date)? in
                guard let date = parseDate(item.userData?.lastPlayedDate) else { return nil }
                return (item, date)
            }
            .max { $0.1 < $1.1 }?
            .0
    }

    static func applySeriesArtwork(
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

    static func episodeItem(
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

    static func applyLibraryState(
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

    static func bestName(new: String?, existing: String?, id: String) -> String {
        if let new, !isWeakName(new, id: id) { return new }
        if let existing, !isWeakName(existing, id: id) { return existing }
        return new ?? existing ?? id
    }

    static func isWeakName(_ name: String?, id: String) -> Bool {
        guard let name else { return true }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == id
    }
}
