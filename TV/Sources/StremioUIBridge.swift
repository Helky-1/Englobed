import Foundation
import StremioKit

extension StremioMeta {
    /// Adapte une meta Stremio vers le modèle d’UI existant (`Item`).
    func asItem(tmdb: TMDBDisplay? = nil) -> Item {
        var item = Item(id: id, name: tmdb?.title ?? name, type: jellyfinType)
        item.overview = tmdb?.overview ?? description
        item.genres = tmdb?.genres ?? genres
        // Même échelle 0–10 que HeroMeta / facts (★ X.X) : IMDb Stremio, sinon TMDB.
        item.communityRating = imdbRating.flatMap(Double.init) ?? tmdb?.rating
        item.productionYear = tmdb?.year ?? releaseInfo.flatMap { Int($0.prefix(4)) }
        if let minutes = tmdb?.runtimeMinutes {
            item.runTimeTicks = Int64(minutes) * 600_000_000
        }
        let posterURL = tmdb?.posterURL?.absoluteString ?? poster
        if let posterURL {
            item.imageTags = ["primary": posterURL]
        }
        if let logo = tmdb?.logoURL?.absoluteString {
            item.imageTags = (item.imageTags ?? [:]).merging(["logo": logo]) { _, new in new }
        }
        if let background = tmdb?.backdropURL?.absoluteString ?? background {
            item.backdropImageTags = [background]
        }
        item.aiostreams = ItemExtension(sharedId: id)
        item.locationType = "File"
        return item
    }

    private var jellyfinType: String {
        switch type.lowercased() {
        case "series": return "Series"
        case "movie": return "Movie"
        default: return type.prefix(1).uppercased() + type.dropFirst()
        }
    }
}

extension StremioVideo {
    func asEpisode(series: StremioMeta) -> Item {
        var item = Item(id: id, name: title ?? id, type: "Episode")
        item.seriesId = series.id
        item.seriesName = series.name
        item.parentIndexNumber = season
        item.indexNumber = episode
        item.overview = overview
        item.premiereDate = released
        if let thumbnail {
            item.imageTags = ["primary": thumbnail]
        } else if let poster = series.poster {
            // Sans still d’épisode, garder l’affiche série (sync bibliothèque / cartes).
            item.imageTags = ["primary": poster]
        }
        item.aiostreams = ItemExtension(sharedId: id)
        item.locationType = "File"
        return item
    }
}

extension Item {
    /// Type Stremio (`movie` / `series`) à partir du type Jellyfin d’affichage.
    var stremioType: String {
        switch type {
        case "Series": return "series"
        case "Episode": return "series"
        case "Movie": return "movie"
        default: return (type ?? "movie").lowercased()
        }
    }

    var stremioID: String { aiostreams?.sharedId ?? id }
}

/// Épisode suivant via la meta Stremio (vidéos triées), pour l’offre « next » du lecteur.
@MainActor
func stremioNextEpisode(after item: Item, session: Session, markUnaired: Bool) async -> Item? {
    guard item.isEpisode else { return nil }
    let seriesID = item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID)
    let addons = session.services.installed
    guard !addons.isEmpty,
          let meta = try? await session.services.metas.meta(type: "series", id: seriesID, addons: addons)
    else { return nil }
    let videos = meta.sortedVideos
    let currentID = item.stremioID
    guard let at = videos.firstIndex(where: { $0.id == currentID || $0.id == item.id }) else { return nil }
    for video in videos.suffix(from: at + 1) {
        // Skip season 0 / specials when advancing.
        guard (video.season ?? 0) > 0 else { continue }
        if markUnaired, let airs = parseDate(video.released), airs > Date() { return nil }
        return video.asEpisode(series: meta)
    }
    return nil
}

extension JellyfinClient {
    /// Affiches / fonds : URLs absolues stockées dans les tags quand la source est Stremio.
    func stremioImageURL(_ item: Item, poster: Bool) -> URL? {
        if poster {
            if let tag = item.tag("Primary"), let url = URL(string: tag), url.scheme != nil { return url }
        } else if let first = item.backdropImageTags?.first, let url = URL(string: first), url.scheme != nil {
            return url
        }
        return nil
    }
}
