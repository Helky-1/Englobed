import EnglobeDCore
import StremioKit
import SwiftUI

extension DetailView {
    /// Rafraîchit vu / favori / nextUp / badges saisons / userData épisodes — sans réseau.
    func refreshUserData() {
        guard let meta else {
            refreshUserDataWithoutMeta()
            return
        }
        let lib = session.services.library.item(
            matching: meta.libraryLookupIDs + [item.stremioID, meta.id],
            nameHint: meta.name
        )
        let episodeIDs = meta.sortedVideos.map(\.id)
        if var painted = full {
            applyLibraryUserData(lib, to: &painted, episodeIDs: episodeIDs)
            if painted.userData != full?.userData { full = painted }
        }
        let isSeries = meta.type.caseInsensitiveCompare("series") == .orderedSame
        guard isSeries else { return }

        let upNext = StremioLibraryBridge.nextUpEpisode(
            from: meta,
            library: lib,
            requireReleased: prefs.markUnaired
        )
        if nextUp != upNext { nextUp = upNext }

        let videos = meta.sortedVideos
        let flags = WatchedBitfield.realign(
            parsed: WatchedBitfield.parse(lib?.state.watched),
            episodeIDs: videos.map(\.id)
        )
        let bySeason = SeasonProgressCalculator.bySeason(
            episodes: videos.map { ($0.id, $0.season ?? 0) },
            flags: flags
        )
        applySeasonProgress(bySeason, metaID: meta.id)

        var seasonsChanged = false
        var updatedSeasons = seasons
        for i in updatedSeasons.indices {
            let number = updatedSeasons[i].indexNumber ?? 0
            let fully = bySeason[number]?.isComplete == true
            let was = updatedSeasons[i].userData?.played == true
            if fully != was {
                var data = updatedSeasons[i].userData ?? UserData()
                data.played = fully
                updatedSeasons[i].userData = data
                seasonsChanged = true
            }
        }
        if seasonsChanged {
            seasons = updatedSeasons
            if let current = season, let refreshed = seasons.first(where: { $0.id == current.id }) {
                season = refreshed
            }
        }

        refreshEpisodeUserData(meta: meta, library: lib)
    }

    func refreshEpisodeUserData(meta: StremioMeta, library: StremioKit.LibraryItem?) {
        guard let seasonNumber = season?.indexNumber else { return }
        let fresh = StremioLibraryBridge.episodes(from: meta, season: seasonNumber, library: library)
        let byId = Dictionary(uniqueKeysWithValues: fresh.map { ($0.id, $0.userData) })
        var episodesChanged = false
        var updatedEpisodes = episodes
        for i in updatedEpisodes.indices {
            guard let data = byId[updatedEpisodes[i].id] else { continue }
            if updatedEpisodes[i].userData != data {
                updatedEpisodes[i].userData = data
                episodesChanged = true
            }
        }
        if episodesChanged { episodes = updatedEpisodes }
    }

    /// Film / fiche sans méta encore en mémoire : met à jour seulement `full.userData`.
    func refreshUserDataWithoutMeta() {
        guard var painted = full ?? (hasHeaderSeed ? item : nil) else { return }
        let lib = session.services.library.item(
            matching: [painted.stremioID, item.stremioID],
            nameHint: painted.name
        )
        applyLibraryUserData(lib, to: &painted)
        if full?.userData != painted.userData {
            full = painted
        }
    }
    func setSeasonWatched(_ seasonItem: Item, watched: Bool) async {
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastSeasonMarkAt, now: now)
        guard gate.accepted else { return }
        lastSeasonMarkAt = gate.nextStamp
        guard let meta, let seasonNumber = seasonItem.indexNumber else { return }
        let episodeIDs = meta.sortedVideos.map(\.id)
        let seasonEpisodeIDs = meta.sortedVideos
            .filter { $0.season == seasonNumber }
            .map(\.id)
        guard !seasonEpisodeIDs.isEmpty else { return }
        let existing = session.services.library.item(
            matching: meta.libraryLookupIDs + [meta.id, shown.stremioID],
            nameHint: meta.name
        )
        let imdb = meta.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let preferred = (imdb?.isEmpty == false ? imdb! : meta.id)
        let row = StremioLibraryBridge.markingSeason(
            series: shown,
            season: seasonNumber,
            watched: watched,
            existing: existing,
            episodeIDs: episodeIDs,
            seasonEpisodeIDs: seasonEpisodeIDs,
            preferredLibraryID: preferred
        )
        if watched {
            await session.services.library.markWatched(row)
        } else {
            await session.services.library.recordProgress(item: row, debounce: false)
        }
        NotificationCenter.default.post(name: .watchStateChanged, object: nil)
    }

    func setPlayed(_ played: Bool) async {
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
    }

    func setFavourite(_ favourite: Bool) async {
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
    }
}
