import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public final class LiveTMDBService: TMDBService, @unchecked Sendable {
    public static let imageBase = "https://image.tmdb.org/t/p/"
    public static let apiBase = URL(string: "https://api.themoviedb.org")!
    /// Cartes saison ~112×168 pt — w342 suffit sur Apple TV 4K.
    public static let seasonPosterSize = "w342"
    static let language = "fr-FR"
    static let enrichCachePrefix = "v10"
    static let seasonCachePrefix = "seasonPosters:v1"

    let tokenProvider: @Sendable () -> String?
    let session: URLSession
    let lock = NSLock()
    var memory: [String: TMDBDisplay] = [:]
    var episodeMemory: [String: [TMDBEpisodeDisplay]] = [:]
    /// Cache posters par id TMDB (pas de trou figé après erreur réseau).
    var seasonPosterMemory: [Int: [Int: URL]] = [:]
    var lastErrorMessage: String?
    let diskDir: URL?

    /// Logs diagnostic (branché sur AppLog côté TV). Ne jamais y mettre le jeton.
    public var diagnosticLog: (@Sendable (String) -> Void)?

    /// Dernière erreur TMDB (jeton manquant, HTTP, décodage) — pour Réglages / logs.
    public var lastError: String? { lock.withLock { lastErrorMessage } }

    public init(
        tokenProvider: @escaping @Sendable () -> String?,
        session: URLSession = .shared,
        cacheDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        self.tokenProvider = tokenProvider
        self.session = session
        if let cacheDirectory {
            let dir = cacheDirectory.appendingPathComponent("EnglobeD/tmdb", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            diskDir = dir
        } else {
            diskDir = nil
        }
    }

    public func enrich(stremioID: String, type: String) async -> TMDBDisplay? {
        let mediaType = type.lowercased() == "series" ? "tv" : "movie"
        let key: String
        let tmdbID: Int?

        if let direct = Self.tmdbID(from: stremioID) {
            key = "\(Self.enrichCachePrefix):\(mediaType):tmdb:\(direct)"
            tmdbID = direct
        } else if let imdb = Self.imdbID(from: stremioID) {
            key = "\(Self.enrichCachePrefix):\(mediaType):\(imdb)"
            tmdbID = nil
        } else {
            recordError("Identifiant non supporté (\(stremioID))")
            return nil
        }

        if let cached = cachedDisplay(key) {
            clearError()
            return cached
        }
        guard let token = tokenProvider(), !token.isEmpty else {
            recordError("Jeton TMDB manquant")
            return nil
        }

        do {
            let resolvedID: Int
            if let tmdbID {
                resolvedID = tmdbID
            } else if let imdb = Self.imdbID(from: stremioID) {
                let find: FindResponse = try await get(
                    path: "/3/find/\(imdb)",
                    query: ["external_source": "imdb_id", "language": Self.language],
                    token: token
                )
                let found = mediaType == "tv" ? find.tv_results?.first?.id : find.movie_results?.first?.id
                guard let found else {
                    recordError("Aucun résultat TMDB pour \(imdb)")
                    return nil
                }
                resolvedID = found
            } else {
                recordError("Identifiant non supporté (\(stremioID))")
                return nil
            }

            if mediaType == "tv" {
                // Un seul détail FR : textes + `seasons[].poster_path` (plus de 2ᵉ GET sans language).
                let detail: TVDetail = try await get(
                    path: "/3/tv/\(resolvedID)",
                    query: ["language": Self.language],
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/tv/\(resolvedID)/images",
                    query: Self.seriesImageQuery,
                    token: token
                )
                let seriesPosterURL = Self.imageURL(
                    detail.poster_path ?? images.posters?.first?.file_path,
                    size: "w500"
                )
                let seasonPosters = Self.seasonPosterMap(from: detail.seasons)
                diag(
                    "enrich tv=\(resolvedID) seasons=\(detail.seasons?.count ?? 0) "
                        + "withPoster=\(seasonPosters.count) seriesPoster=\(seriesPosterURL?.lastPathComponent ?? "nil")"
                )
                let display = TMDBDisplay(
                    title: nonEmpty(detail.name),
                    overview: nonEmpty(detail.overview),
                    tagline: nonEmpty(detail.tagline),
                    status: Self.seriesStatus(detail.status),
                    posterURL: seriesPosterURL,
                    backdropURL: Self.imageURL(detail.backdrop_path ?? images.backdrops?.first?.file_path, size: "w1280"),
                    logoURL: Self.imageURL(images.logos?.first?.file_path, size: "w500"),
                    year: detail.first_air_date.flatMap { Int($0.prefix(4)) },
                    runtimeMinutes: detail.episode_run_time?.first,
                    genres: detail.genres?.map(\.name).filter { !$0.isEmpty },
                    rating: detail.vote_average.flatMap { $0 > 0 ? $0 : nil },
                    tmdbID: resolvedID,
                    seasonPosterURLs: seasonPosters.isEmpty ? nil : seasonPosters,
                    originalLanguage: detail.original_language
                )
                storeDisplay(key, display)
                clearError()
                return display
            } else {
                let detail: MovieDetail = try await get(
                    path: "/3/movie/\(resolvedID)",
                    query: Self.movieDetailQuery,
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/movie/\(resolvedID)/images",
                    query: Self.seriesImageQuery,
                    token: token
                )
                var display = TMDBDisplay(
                    title: nonEmpty(detail.title),
                    overview: nonEmpty(detail.overview),
                    tagline: nonEmpty(detail.tagline),
                    status: nil,
                    posterURL: Self.imageURL(detail.poster_path ?? images.posters?.first?.file_path, size: "w500"),
                    backdropURL: Self.imageURL(detail.backdrop_path ?? images.backdrops?.first?.file_path, size: "w1280"),
                    logoURL: Self.imageURL(images.logos?.first?.file_path, size: "w500"),
                    year: detail.release_date.flatMap { Int($0.prefix(4)) },
                    runtimeMinutes: detail.runtime,
                    genres: detail.genres?.map(\.name).filter { !$0.isEmpty },
                    rating: detail.vote_average.flatMap { $0 > 0 ? $0 : nil },
                    tmdbID: resolvedID,
                    originalLanguage: detail.original_language
                )
                applyMovieCredits(from: detail, to: &display)
                storeDisplay(key, display)
                clearError()
                return display
            }
        } catch {
            recordError(Self.describe(error))
            return nil
        }
    }

    public func episodes(stremioID: String, season: Int) async -> [TMDBEpisodeDisplay] {
        let cacheKey = "\(stremioID.lowercased()):\(season)"
        if let hit = lock.withLock({ episodeMemory[cacheKey] }) { return hit }
        guard let display = await enrich(stremioID: stremioID, type: "series"),
              let tmdbID = display.tmdbID,
              let token = tokenProvider(), !token.isEmpty
        else { return [] }

        do {
            let seasonDetail: SeasonDetail = try await get(
                path: "/3/tv/\(tmdbID)/season/\(season)",
                query: ["language": Self.language],
                token: token
            )
            let rows = (seasonDetail.episodes ?? []).compactMap { ep -> TMDBEpisodeDisplay? in
                guard let number = ep.episode_number else { return nil }
                return TMDBEpisodeDisplay(
                    episodeNumber: number,
                    name: nonEmpty(ep.name),
                    overview: nonEmpty(ep.overview),
                    stillURL: Self.imageURL(ep.still_path, size: "w500"),
                    runtimeMinutes: ep.runtime
                )
            }
            lock.withLock { episodeMemory[cacheKey] = rows }
            return rows
        } catch {
            recordError(Self.describe(error))
            return []
        }
    }

    public func seasonPosters(stremioID: String) async -> [Int: URL] {
        let display = await enrich(stremioID: stremioID, type: "series")
        let tmdbID: Int?
        if let id = display?.tmdbID {
            tmdbID = id
        } else {
            tmdbID = await resolveTMDBID(stremioID: stremioID, mediaType: "tv")
        }
        guard let tmdbID else {
            diag("seasonPosters: pas de tmdbID pour \(stremioID)")
            return display?.seasonPosterURLs ?? [:]
        }

        if let cached = cachedSeasonPosters(tmdbID) {
            diag("seasonPosters cache hit tmdb=\(tmdbID) count=\(cached.count)")
            return cached
        }

        guard let token = tokenProvider(), !token.isEmpty else {
            recordError("Jeton TMDB manquant")
            return display?.seasonPosterURLs ?? [:]
        }

        do {
            let detail: TVDetail = try await get(
                path: "/3/tv/\(tmdbID)",
                query: ["language": Self.language],
                token: token
            )
            let seasonRows = (detail.seasons ?? []).compactMap { season -> (Int, String?)? in
                guard let number = season.season_number else { return nil }
                return (number, season.poster_path)
            }
            var map = Self.seasonPosterMap(paths: seasonRows.map { (season: $0.0, posterPath: $0.1) })
            let missing = Self.seasonsMissingPoster(paths: seasonRows.map { (season: $0.0, posterPath: $0.1) })
            diag(
                "seasonPosters tmdb=\(tmdbID) detailSeasons=\(seasonRows.map(\.0)) "
                    + "fromPath=\(map.keys.sorted()) missing=\(missing)"
            )

            var transportFailures = 0
            if !missing.isEmpty {
                await withTaskGroup(of: (Int, URL?, Bool).self) { group in
                    for number in missing {
                        group.addTask {
                            await self.fetchSeasonPoster(tmdbID: tmdbID, season: number, token: token)
                        }
                    }
                    for await (number, url, ok) in group {
                        if let url {
                            map[number] = url
                            diag("saison \(number): images/detail → \(url.lastPathComponent)")
                        } else if ok {
                            diag("saison \(number): pas de poster TMDB")
                        } else {
                            transportFailures += 1
                            diag("saison \(number): échec réseau (non mis en cache)")
                        }
                    }
                }
            }

            if Self.shouldPersistSeasonPosterCache(transportFailures: transportFailures) {
                storeSeasonPosters(tmdbID, map)
            }
            clearError()
            return map
        } catch {
            recordError(Self.describe(error))
            diag("seasonPosters erreur: \(Self.describe(error))")
            return display?.seasonPosterURLs ?? [:]
        }
    }

    /// `/season/{n}/images` puis détail saison. `ok == false` = erreur transport.
    func fetchSeasonPoster(
        tmdbID: Int,
        season: Int,
        token: String
    ) async -> (Int, URL?, Bool) {
        do {
            let images: ImagesResponse = try await get(
                path: "/3/tv/\(tmdbID)/season/\(season)/images",
                query: Self.seasonImagesQuery,
                token: token
            )
            if let path = Self.preferredSeasonPosterPath(from: images.posters),
               let url = Self.imageURL(path, size: Self.seasonPosterSize) {
                return (season, url, true)
            }
            let detail: SeasonDetail = try await get(
                path: "/3/tv/\(tmdbID)/season/\(season)",
                query: [:],
                token: token
            )
            let path = Self.coalesceSeasonPosterPath(
                imagesPath: nil,
                detailPosterPath: detail.poster_path
            )
            return (season, Self.imageURL(path, size: Self.seasonPosterSize), true)
        } catch {
            return (season, nil, false)
        }
    }

    func resolveTMDBID(stremioID: String, mediaType: String) async -> Int? {
        if let direct = Self.tmdbID(from: stremioID) { return direct }
        guard let imdb = Self.imdbID(from: stremioID),
              let token = tokenProvider(), !token.isEmpty
        else { return nil }
        do {
            let find: FindResponse = try await get(
                path: "/3/find/\(imdb)",
                query: ["external_source": "imdb_id", "language": Self.language],
                token: token
            )
            return mediaType == "tv" ? find.tv_results?.first?.id : find.movie_results?.first?.id
        } catch {
            recordError(Self.describe(error))
            return nil
        }
    }

    /// Vide mémoire + disque (ex. après effacement du jeton).
    public func clearCache() {
        lock.withLock {
            memory.removeAll()
            episodeMemory.removeAll()
            seasonPosterMemory.removeAll()
            lastErrorMessage = nil
        }
        guard let diskDir else { return }
        try? FileManager.default.removeItem(at: diskDir)
        try? FileManager.default.createDirectory(at: diskDir, withIntermediateDirectories: true)
    }

    func recordError(_ message: String) {
        lock.withLock { lastErrorMessage = message }
    }

    func clearError() {
        lock.withLock { lastErrorMessage = nil }
    }

    func diag(_ message: String) {
        diagnosticLog?(message)
    }

    static func describe(_ error: Error) -> String {
        if let api = error as? StremioAPIError {
            return api.errorDescription ?? "Erreur TMDB"
        }
        return error.localizedDescription
    }

    func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - DTOs

    struct FindResponse: Decodable {
        var movie_results: [FindHit]?
        var tv_results: [FindHit]?
    }

    struct FindHit: Decodable { var id: Int }

    struct Genre: Decodable { var name: String }

    struct MovieDetail: Decodable {
        var title: String?
        var overview: String?
        var tagline: String?
        var poster_path: String?
        var backdrop_path: String?
        var release_date: String?
        var runtime: Int?
        var genres: [Genre]?
        var vote_average: Double?
        var original_language: String?
        var original_title: String?
        var production_countries: [ProductionCountry]?
        var credits: CreditsResponse?
        var release_dates: ReleaseDatesResponse?
        var recommendations: RecommendationsResponse?
    }

    struct TVDetail: Decodable {
        var name: String?
        var overview: String?
        var tagline: String?
        var status: String?
        var poster_path: String?
        var backdrop_path: String?
        var first_air_date: String?
        var episode_run_time: [Int]?
        var genres: [Genre]?
        var vote_average: Double?
        var original_language: String?
        var seasons: [TVSeason]?
    }

    struct TVSeason: Decodable {
        var season_number: Int?
        var poster_path: String?
    }

    struct SeasonDetail: Decodable {
        var poster_path: String?
        var episodes: [SeasonEpisode]?
    }

    struct SeasonEpisode: Decodable {
        var episode_number: Int?
        var name: String?
        var overview: String?
        var still_path: String?
        var runtime: Int?
    }

    struct ImagesResponse: Decodable {
        var posters: [ImageHit]?
        var backdrops: [ImageHit]?
        var logos: [ImageHit]?
    }

    struct ImageHit: Decodable {
        var file_path: String?
        var iso_639_1: String?
        var vote_average: Double?
    }
}
