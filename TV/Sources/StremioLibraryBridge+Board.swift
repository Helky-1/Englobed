import Foundation
import StremioKit
// MARK: - Board / decorate

extension StremioLibraryBridge {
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
}
