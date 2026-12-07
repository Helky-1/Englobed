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

    /// Marque une saison vue / non vue dans la bitfield (autres saisons intactes).
    /// Comme un épisode : ne raz pas `timesWatched` de la série.
    static func markingSeason(
        series: Item,
        season: Int,
        watched: Bool,
        existing: LibraryItem?,
        episodeIDs: [String],
        seasonEpisodeIDs: [String],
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
            row.state.watched = WatchedBitfield.markingSeason(
                raw: existing?.state.watched ?? row.state.watched,
                episodeIDs: episodeIDs,
                inSeason: season,
                watched: watched
            )
        }
        let flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(row.state.watched),
            episodeIDs: episodeIDs
        )
        let anyWatched = flags.contains(true)
        if watched {
            row.state.flaggedWatched = max(1, row.state.flaggedWatched)
            if row.state.timesWatched == 0 { row.state.timesWatched = 1 }
            row.state.timeOffset = row.state.duration > 0 ? row.state.duration : row.state.timeOffset
            if let last = seasonEpisodeIDs.last {
                row.state.video_id = last
            }
        } else {
            // Comme `markingEpisode(watched: false)` : pas de raz `timesWatched`.
            row.state.timeOffset = 0
            if anyWatched {
                row.state.flaggedWatched = max(1, row.state.flaggedWatched)
            } else {
                row.state.flaggedWatched = 0
                row.state.video_id = nil
            }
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
}
