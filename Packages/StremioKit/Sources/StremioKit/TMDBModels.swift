import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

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
        originalLanguage: String? = nil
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
    func episodes(stremioID: String, season: Int) async -> [TMDBEpisodeDisplay]
    /// Posters de saison TMDB (`season_number` → URL) ; complète via `/images` si besoin.
    func seasonPosters(stremioID: String) async -> [Int: URL]
}
