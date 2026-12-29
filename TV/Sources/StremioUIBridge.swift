import Foundation
import StremioKit

extension StremioMeta {
    /// Adapte une meta Stremio vers le modèle métier UI (`MediaItem`).
    /// Prefers non-empty TMDB FR fields (title, overview, genres, tagline, status).
    func asMediaItem(tmdb: TMDBDisplay? = nil) -> MediaItem {
        var item = MediaItem(id: id, name: nonEmpty(tmdb?.title) ?? name, type: mediaType)
        item.originalTitle = nonEmpty(tmdb?.originalTitle)
        item.overview = nonEmpty(tmdb?.overview) ?? description
        item.genres = nonEmptyList(tmdb.flatMap { $0.genres }) ?? nonEmptyList(genres)
        item.tags = nonEmptyList(tags)
        item.originCountry = nonEmpty(tmdb?.country) ?? nonEmpty(country)
        item.originalLanguage = nonEmpty(tmdb?.originalLanguage) ?? nonEmpty(language)
        item.officialRating = nonEmpty(tmdb?.officialRating)
        item.premiereDate = nonEmpty(tmdb?.releaseDate)
        if let tagline = nonEmpty(tmdb?.tagline) {
            item.taglines = [tagline]
        }
        if let status = nonEmpty(tmdb?.status) {
            item.status = status
        }
        var people: [Person] = []
        for (index, name) in (tmdb?.directors ?? []).enumerated() {
            people.append(Person(
                id: "director:\(index):\(name)",
                name: name,
                role: nil,
                type: "Director",
                primaryImageTag: nil
            ))
        }
        for (index, name) in (tmdb?.writers ?? []).enumerated() {
            people.append(Person(
                id: "writer:\(index):\(name)",
                name: name,
                role: nil,
                type: "Writer",
                primaryImageTag: nil
            ))
        }
        for (index, actor) in (tmdb?.actors ?? []).enumerated() {
            people.append(Person(
                id: "actor:\(index):\(actor.name)",
                name: actor.name,
                role: actor.role,
                type: "Actor",
                primaryImageTag: actor.imageURL?.absoluteString
            ))
        }
        if !people.isEmpty { item.people = people }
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
        item.aiostreams = MediaItemExtension(sharedId: id)
        item.locationType = "File"
        if let imdb = imdbID ?? LiveTMDBService.imdbID(from: id) {
            item.providerIds = ["Imdb": imdb]
        }
        return item
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func nonEmptyList(_ values: [String]?) -> [String]? {
        guard let values else { return nil }
        var seen = Set<String>()
        let cleaned = values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0.lowercased()).inserted }
        return cleaned.isEmpty ? nil : cleaned
    }

    /// Compat anciens call sites.
    func asItem(tmdb: TMDBDisplay? = nil) -> MediaItem { asMediaItem(tmdb: tmdb) }

    private var mediaType: String {
        switch type.lowercased() {
        case "series": return MediaKind.series.rawValue
        case "movie": return MediaKind.movie.rawValue
        case "tv": return MediaKind.stremioTV.rawValue
        case "channel": return MediaKind.stremioChannel.rawValue
        default: return type.prefix(1).uppercased() + type.dropFirst()
        }
    }
}

extension TMDBRecommendation {
    func asMediaItem() -> MediaItem? {
        guard let imdb = LiveTMDBService.imdbID(from: id) else { return nil }
        let itemType = type == "series" ? MediaKind.series.rawValue : MediaKind.movie.rawValue
        var item = MediaItem(id: imdb, name: title, type: itemType)
        item.overview = overview
        item.productionYear = year
        item.communityRating = rating
        item.aiostreams = MediaItemExtension(sharedId: imdb)
        item.locationType = "File"
        item.providerIds = ["Imdb": imdb]
        if let posterURL {
            item.imageTags = ["primary": posterURL.absoluteString]
        }
        if let backdropURL {
            item.backdropImageTags = [backdropURL.absoluteString]
        }
        return item
    }
}

extension StremioVideo {
    func asEpisode(series: StremioMeta) -> MediaItem {
        var item = MediaItem(id: id, name: title ?? id, type: MediaKind.episode.rawValue)
        item.seriesId = series.id
        item.seriesName = series.name
        item.parentIndexNumber = season
        item.indexNumber = episode
        item.overview = overview
        item.genres = series.genres
        item.tags = series.tags
        item.originCountry = series.country
        item.originalLanguage = series.language
        item.premiereDate = released
        if let thumbnail {
            item.imageTags = ["primary": thumbnail]
        } else if let poster = series.poster {
            // Sans still d’épisode, garder l’affiche série (sync bibliothèque / cartes).
            item.imageTags = ["primary": poster]
        }
        item.aiostreams = MediaItemExtension(sharedId: id)
        item.locationType = "File"
        if let imdb = series.imdbID ?? LiveTMDBService.imdbID(from: series.id) {
            item.providerIds = ["Imdb": imdb]
        }
        return item
    }
}

extension MediaItem {
    /// Type Stremio (`movie` / `series` / `tv` / `channel`) à partir du kind d’affichage.
    var stremioType: String {
        switch kind {
        case .series, .episode: return "series"
        case .movie: return "movie"
        case .stremioTV: return "tv"
        case .stremioChannel: return "channel"
        default: return (type ?? "movie").lowercased()
        }
    }

    var stremioID: String { externalId }

    func inheritingAnimeMetadata(from source: MediaItem) -> MediaItem {
        var item = self
        item.seriesId = item.seriesId ?? source.externalId
        item.seriesName = item.seriesName ?? source.seriesName ?? source.name
        item.genres = source.genres
        item.tags = source.tags
        item.originCountry = source.originCountry
        item.originalLanguage = source.originalLanguage
        if item.people == nil { item.people = source.people }
        var providerIDs = source.providerIds ?? [:]
        providerIDs.merge(item.providerIds ?? [:]) { _, current in current }
        item.providerIds = providerIDs.isEmpty ? nil : providerIDs
        return item
    }
}

/// Épisode suivant via la meta Stremio (vidéos triées), pour l’offre « next » du lecteur.
@MainActor
func stremioNextEpisode(after item: MediaItem, session: Session, markUnaired: Bool) async -> MediaItem? {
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
        return video.asEpisode(series: meta).inheritingAnimeMetadata(from: item)
    }
    return nil
}
