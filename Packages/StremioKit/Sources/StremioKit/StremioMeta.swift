import Foundation

public struct StremioVideo: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String?
    public var season: Int?
    public var episode: Int?
    public var released: String?
    public var thumbnail: String?
    public var overview: String?

    public init(id: String, title: String? = nil, season: Int? = nil, episode: Int? = nil,
                released: String? = nil, thumbnail: String? = nil, overview: String? = nil) {
        self.id = id
        self.title = title
        self.season = season
        self.episode = episode
        self.released = released
        self.thumbnail = thumbnail
        self.overview = overview
    }
}

extension StremioVideo: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, title, name, season, episode, number, released, thumbnail, overview, description
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        // Cinemeta utilise `name` ; d’autres addons `title`.
        title = Self.firstNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .title),
            try c.decodeIfPresent(String.self, forKey: .name)
        )
        season = try c.decodeIfPresent(Int.self, forKey: .season)
        episode = try c.decodeIfPresent(Int.self, forKey: .episode)
            ?? (try c.decodeIfPresent(Int.self, forKey: .number))
        released = try c.decodeIfPresent(String.self, forKey: .released)
        thumbnail = try c.decodeIfPresent(String.self, forKey: .thumbnail)
        overview = Self.firstNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .overview),
            try c.decodeIfPresent(String.self, forKey: .description)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(title, forKey: .title)
        try c.encodeIfPresent(season, forKey: .season)
        try c.encodeIfPresent(episode, forKey: .episode)
        try c.encodeIfPresent(released, forKey: .released)
        try c.encodeIfPresent(thumbnail, forKey: .thumbnail)
        try c.encodeIfPresent(overview, forKey: .overview)
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for value in values {
            guard let value else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }
}

public struct StremioMeta: Hashable, Sendable, Identifiable {
    public var id: String
    public var type: String
    public var name: String
    public var poster: String?
    public var background: String?
    public var description: String?
    public var releaseInfo: String?
    public var genres: [String]?
    public var runtime: String?
    public var imdbRating: String?
    /// Cinemeta / addons : `imdb_id` (souvent égal à `id` en `tt…`).
    public var imdbID: String?
    /// Cinemeta : `moviedb_id` (TMDB), pour croiser bibliothèque / addons `tmdb:`.
    public var moviedbID: String?
    public var videos: [StremioVideo]?
    public var tags: [String]?
    public var country: String?
    public var language: String?

    public init(id: String, type: String, name: String, poster: String? = nil, background: String? = nil,
                description: String? = nil, releaseInfo: String? = nil, genres: [String]? = nil,
                runtime: String? = nil, imdbRating: String? = nil, imdbID: String? = nil,
                moviedbID: String? = nil, videos: [StremioVideo]? = nil, tags: [String]? = nil,
                country: String? = nil, language: String? = nil) {
        self.id = id
        self.type = type
        self.name = name
        self.poster = poster
        self.background = background
        self.description = description
        self.releaseInfo = releaseInfo
        self.genres = genres
        self.runtime = runtime
        self.imdbRating = imdbRating
        self.imdbID = imdbID
        self.moviedbID = moviedbID
        self.videos = videos
        self.tags = tags
        self.country = country
        self.language = language
    }

    /// Ids sous lesquels la ligne `libraryItem` Stremio peut être stockée.
    public var libraryLookupIDs: [String] {
        var ids: [String] = [id]
        if let imdbID, !imdbID.isEmpty { ids.append(imdbID) }
        if let root = id.split(separator: ":").first.map(String.init),
           root.lowercased().hasPrefix("tt"), root.count > 2 {
            ids.append(root)
        }
        if let moviedbID, !moviedbID.isEmpty {
            ids.append("tmdb:\(moviedbID)")
            ids.append(moviedbID)
        }
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    /// Id préféré pour l’enrichissement TMDB FR : `tt…`, sinon `tmdb:…`, sinon l’id meta.
    public var tmdbLookupID: String {
        if let imdbID, LiveTMDBService.imdbID(from: imdbID) != nil { return imdbID }
        if LiveTMDBService.imdbID(from: id) != nil { return id }
        if let moviedbID, !moviedbID.isEmpty { return "tmdb:\(moviedbID)" }
        if LiveTMDBService.tmdbID(from: id) != nil { return id }
        return id
    }
}

extension StremioMeta: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, type, name, poster, background, description, releaseInfo, genres, runtime
        case imdbRating, videos, tags, country, language
        case imdbID = "imdb_id"
        case moviedbID = "moviedb_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        name = try c.decode(String.self, forKey: .name)
        poster = try c.decodeIfPresent(String.self, forKey: .poster)
        background = try c.decodeIfPresent(String.self, forKey: .background)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        releaseInfo = try c.decodeIfPresent(String.self, forKey: .releaseInfo)
        genres = try c.decodeIfPresent([String].self, forKey: .genres)
        runtime = try c.decodeIfPresent(String.self, forKey: .runtime)
        imdbRating = try c.decodeIfPresent(String.self, forKey: .imdbRating)
        imdbID = try c.decodeIfPresent(String.self, forKey: .imdbID)
        if let intID = try c.decodeIfPresent(Int.self, forKey: .moviedbID) {
            moviedbID = String(intID)
        } else {
            moviedbID = try c.decodeIfPresent(String.self, forKey: .moviedbID)
        }
        videos = try c.decodeIfPresent([StremioVideo].self, forKey: .videos)
        tags = Self.stringList(from: c, for: .tags)
        country = Self.firstString(from: c, for: .country)
        language = Self.firstString(from: c, for: .language)
    }

    private static func stringList(
        from container: KeyedDecodingContainer<CodingKeys>,
        for key: CodingKeys
    ) -> [String]? {
        if let values = try? container.decode([String].self, forKey: key) { return values }
        guard let value = try? container.decode(String.self, forKey: key) else { return nil }
        return [value]
    }

    private static func firstString(
        from container: KeyedDecodingContainer<CodingKeys>,
        for key: CodingKeys
    ) -> String? {
        if let value = try? container.decode(String.self, forKey: key) { return value }
        return (try? container.decode([String].self, forKey: key))?.first
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(type, forKey: .type)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(poster, forKey: .poster)
        try c.encodeIfPresent(background, forKey: .background)
        try c.encodeIfPresent(description, forKey: .description)
        try c.encodeIfPresent(releaseInfo, forKey: .releaseInfo)
        try c.encodeIfPresent(genres, forKey: .genres)
        try c.encodeIfPresent(runtime, forKey: .runtime)
        try c.encodeIfPresent(imdbRating, forKey: .imdbRating)
        try c.encodeIfPresent(imdbID, forKey: .imdbID)
        try c.encodeIfPresent(moviedbID, forKey: .moviedbID)
        try c.encodeIfPresent(videos, forKey: .videos)
        try c.encodeIfPresent(tags, forKey: .tags)
        try c.encodeIfPresent(country, forKey: .country)
        try c.encodeIfPresent(language, forKey: .language)
    }
}

extension StremioMeta {

    /// Episodes sorted by season, episode, then release date (for `watched` bitfield).
    public var sortedVideos: [StremioVideo] {
        (videos ?? []).sorted { a, b in
            let sa = a.season ?? 0, sb = b.season ?? 0
            if sa != sb { return sa < sb }
            let ea = a.episode ?? 0, eb = b.episode ?? 0
            if ea != eb { return ea < eb }
            return (a.released ?? "") < (b.released ?? "")
        }
    }

    /// Series id from an episode id `series:season:episode` (last two numeric segments).
    public static func seriesID(fromEpisodeID id: String) -> String {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3,
              Int(parts[parts.count - 1]) != nil,
              Int(parts[parts.count - 2]) != nil
        else { return id }
        return parts.dropLast(2).joined(separator: ":")
    }
}

public struct CatalogResponse: Codable, Hashable, Sendable {
    public var metas: [StremioMeta]
}

public struct MetaResponse: Codable, Hashable, Sendable {
    public var meta: StremioMeta
}
