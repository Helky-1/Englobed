import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct TMDBCreditPerson: Hashable, Sendable, Codable {
    public var name: String
    public var role: String?
    public var imageURL: URL?

    public init(name: String, role: String? = nil, imageURL: URL? = nil) {
        self.name = name
        self.role = role
        self.imageURL = imageURL
    }
}

public struct TMDBRecommendation: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var tmdbID: Int
    public var type: String
    public var title: String
    public var overview: String?
    public var posterURL: URL?
    public var backdropURL: URL?
    public var year: Int?
    public var rating: Double?

    public init(
        id: String,
        tmdbID: Int,
        type: String,
        title: String,
        overview: String? = nil,
        posterURL: URL? = nil,
        backdropURL: URL? = nil,
        year: Int? = nil,
        rating: Double? = nil
    ) {
        self.id = id
        self.tmdbID = tmdbID
        self.type = type
        self.title = title
        self.overview = overview
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.year = year
        self.rating = rating
    }
}

/// Enrichissement d’affichage FR via TMDB (annexe C). Les ids Stremio restent la référence.
public struct TMDBDisplay: Hashable, Sendable, Codable {
    public var title: String?
    public var overview: String?
    public var tagline: String?
    public var status: String?
    public var posterURL: URL?
    public var backdropURL: URL?
    public var logoURL: URL?
    public var year: Int?
    public var runtimeMinutes: Int?
    public var genres: [String]?
    /// Note utilisateurs TMDB (`vote_average`), échelle 0–10 — même usage que `Item.communityRating`.
    public var rating: Double?
    /// Id numérique TMDB (saison / crédits).
    public var tmdbID: Int?
    /// Posters de saison (`season_number` → URL w342), issus du détail TV.
    public var seasonPosterURLs: [Int: URL]?
    public var originalLanguage: String?
    public var directors: [String]?
    public var writers: [String]?
    public var actors: [TMDBCreditPerson]?
    public var officialRating: String?
    public var releaseDate: String?
    public var country: String?
    public var originalTitle: String?
    public var recommendations: [TMDBRecommendation]?

    public init(
        title: String? = nil,
        overview: String? = nil,
        tagline: String? = nil,
        status: String? = nil,
        posterURL: URL? = nil,
        backdropURL: URL? = nil,
        logoURL: URL? = nil,
        year: Int? = nil,
        runtimeMinutes: Int? = nil,
        genres: [String]? = nil,
        rating: Double? = nil,
        tmdbID: Int? = nil,
        seasonPosterURLs: [Int: URL]? = nil,
        originalLanguage: String? = nil,
        directors: [String]? = nil,
        writers: [String]? = nil,
        actors: [TMDBCreditPerson]? = nil,
        officialRating: String? = nil,
        releaseDate: String? = nil,
        country: String? = nil,
        originalTitle: String? = nil,
        recommendations: [TMDBRecommendation]? = nil
    ) {
        self.title = title
        self.overview = overview
        self.tagline = tagline
        self.status = status
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.logoURL = logoURL
        self.year = year
        self.runtimeMinutes = runtimeMinutes
        self.genres = genres
        self.rating = rating
        self.tmdbID = tmdbID
        self.seasonPosterURLs = seasonPosterURLs
        self.originalLanguage = originalLanguage
        self.directors = directors
        self.writers = writers
        self.actors = actors
        self.officialRating = officialRating
        self.releaseDate = releaseDate
        self.country = country
        self.originalTitle = originalTitle
        self.recommendations = recommendations
    }
}

/// Épisode TMDB (langue `fr-FR`) pour superposer titres / synopsis sur la fiche série.
public struct TMDBEpisodeDisplay: Hashable, Sendable, Codable {
    public var episodeNumber: Int
    public var name: String?
    public var overview: String?
    public var stillURL: URL?
    public var runtimeMinutes: Int?

    public init(
        episodeNumber: Int,
        name: String? = nil,
        overview: String? = nil,
        stillURL: URL? = nil,
        runtimeMinutes: Int? = nil
    ) {
        self.episodeNumber = episodeNumber
        self.name = name
        self.overview = overview
        self.stillURL = stillURL
        self.runtimeMinutes = runtimeMinutes
    }
}

public protocol TMDBService: Sendable {
    func enrich(stremioID: String, type: String) async -> TMDBDisplay?
    func recommendations(stremioID: String, type: String) async -> [TMDBRecommendation]
    func episodes(stremioID: String, season: Int) async -> [TMDBEpisodeDisplay]
    /// Posters de saison TMDB (`season_number` → URL) ; complète via `/images` si besoin.
    func seasonPosters(stremioID: String) async -> [Int: URL]
}
