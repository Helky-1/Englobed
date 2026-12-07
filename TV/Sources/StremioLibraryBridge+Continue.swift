import Foundation
import StremioKit
// MARK: - Continue / Next up

extension StremioLibraryBridge {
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
    static func enrichContinueItem(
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

    static func hasDisplayArt(_ item: Item) -> Bool {
        item.tag("Primary") != nil
            || item.tag("Logo") != nil
            || !(item.backdropImageTags?.isEmpty ?? true)
    }

}
