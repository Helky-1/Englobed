import Foundation
import StremioKit

extension StremioMeta {
    /// Adapte une meta Stremio vers le modèle d’UI existant (`Item`).
    func asItem() -> Item {
        var item = Item(id: id, name: name, type: jellyfinType)
        item.overview = description
        item.genres = genres
        item.communityRating = imdbRating.flatMap(Double.init)
        item.productionYear = releaseInfo.flatMap { Int($0.prefix(4)) }
        if let poster, let url = URL(string: poster) {
            item.imageTags = ["primary": url.absoluteString]
        }
        if let background {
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
