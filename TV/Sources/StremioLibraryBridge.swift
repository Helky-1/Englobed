import Foundation
import StremioKit

enum StremioLibraryBridge {
    /// Construit / met à jour une ligne `libraryItem` à partir de la lecture en cours.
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

        return LibraryItem(
            _id: id,
            name: playable.isEpisode ? (playable.seriesName ?? playable.name ?? id) : (playable.name ?? id),
            type: type,
            poster: playable.tag("Primary"),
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
        applyLibraryState(library, to: &item)
        return item
    }

    /// Affiche film / série (pas l’épisode en cours) pour la bibliothèque / favoris.
    static func asBoardItem(_ library: LibraryItem) -> Item {
        var item = Item(id: library._id, name: library.name, type: library.type == "series" ? "Series" : "Movie")
        applyLibraryState(library, to: &item)
        return item
    }

    private static func applyLibraryState(_ library: LibraryItem, to item: inout Item) {
        if let poster = library.poster {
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
        item.aiostreams = ItemExtension(sharedId: library.state.video_id ?? library._id)
        item.locationType = "File"
    }
}
