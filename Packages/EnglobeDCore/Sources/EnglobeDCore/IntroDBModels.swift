import Foundation

/// Segment skippable IntroDB (secondes).
public struct IntroDBSegment: Hashable, Sendable, Codable, Identifiable {
    public var type: String
    public var start: Double
    public var end: Double

    public var id: String { "\(type):\(String(format: "%.3f", start))" }

    public init(type: String, start: Double, end: Double) {
        self.type = type
        self.start = start
        self.end = end
    }
}

/// Clé de cache / requête IntroDB.
public struct IntroDBQuery: Hashable, Sendable, Codable {
    public var imdbID: String
    public var isMovie: Bool
    public var season: Int?
    public var episode: Int?

    public init(imdbID: String, isMovie: Bool, season: Int? = nil, episode: Int? = nil) {
        self.imdbID = imdbID
        self.isMovie = isMovie
        self.season = season
        self.episode = episode
    }

    /// `imdbID` (film) ou `imdbID:S:E` (épisode).
    public var cacheKey: String {
        if isMovie { return imdbID }
        let s = season ?? 0
        let e = episode ?? 0
        return "\(imdbID):\(s):\(e)"
    }

    public var queryItems: [URLQueryItem] {
        var list = [URLQueryItem(name: "imdb_id", value: imdbID)]
        if isMovie {
            list.append(URLQueryItem(name: "is_movie", value: "true"))
        } else if let season, let episode {
            list.append(URLQueryItem(name: "season", value: String(season)))
            list.append(URLQueryItem(name: "episode", value: String(episode)))
        }
        return list
    }
}

/// Compteurs mémoire (diagnostics / logs).
public struct IntroDBStats: Sendable, Equatable {
    public var cacheHits = 0
    public var cacheMisses = 0
    public var networkOK = 0
    public var empty404 = 0
    public var rateLimited429 = 0
    public var errors = 0
    public var validationRejects = 0

    public init() {}

    public var summary: String {
        "hits=\(cacheHits) miss=\(cacheMisses) ok=\(networkOK) empty=\(empty404) 429=\(rateLimited429) err=\(errors) reject=\(validationRejects)"
    }
}

/// Entrée disque / mémoire.
struct IntroDBCacheRecord: Codable, Sendable {
    var fetchedAt: Date
    var segments: [IntroDBSegment]
    /// `true` = résultat vide (404 / payload vide) — TTL court.
    var isEmpty: Bool
}

public enum IntroDBFetchSource: String, Sendable {
    case memoryCache = "cache-mem"
    case diskCache = "cache-disk"
    case network = "network"
    case chapters = "chapters"
    case none = "none"
}
