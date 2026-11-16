import Foundation

public struct StremioVideo: Codable, Hashable, Sendable, Identifiable {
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

public struct StremioMeta: Codable, Hashable, Sendable, Identifiable {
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
    public var videos: [StremioVideo]?

    public init(id: String, type: String, name: String, poster: String? = nil, background: String? = nil,
                description: String? = nil, releaseInfo: String? = nil, genres: [String]? = nil,
                runtime: String? = nil, imdbRating: String? = nil, videos: [StremioVideo]? = nil) {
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
        self.videos = videos
    }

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
