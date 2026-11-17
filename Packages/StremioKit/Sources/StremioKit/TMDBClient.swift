import Foundation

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
    /// Posters de saison (`season_number` → URL w500), issus du détail TV.
    public var seasonPosterURLs: [Int: URL]?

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
        seasonPosterURLs: [Int: URL]? = nil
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

public final class LiveTMDBService: TMDBService, @unchecked Sendable {
    public static let imageBase = "https://image.tmdb.org/t/p/"
    public static let apiBase = URL(string: "https://api.themoviedb.org")!
    private static let language = "fr-FR"

    private let tokenProvider: @Sendable () -> String?
    private let session: URLSession
    private let lock = NSLock()
    private var memory: [String: TMDBDisplay] = [:]
    private var episodeMemory: [String: [TMDBEpisodeDisplay]] = [:]
    private var seasonPosterMemory: [String: [Int: URL]] = [:]
    private let diskDir: URL?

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

        // Préfixe v3 : inclut `seasonPosterURLs` (v2 sans posters de saison).
        if let direct = Self.tmdbID(from: stremioID) {
            key = "v3:\(mediaType):tmdb:\(direct)"
            tmdbID = direct
        } else if let imdb = Self.imdbID(from: stremioID) {
            key = "v3:\(mediaType):\(imdb)"
            tmdbID = nil
        } else {
            return nil
        }

        if let cached = cached(key) { return cached }
        guard let token = tokenProvider(), !token.isEmpty else { return nil }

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
                guard let found else { return nil }
                resolvedID = found
            } else {
                return nil
            }

            if mediaType == "tv" {
                let detail: TVDetail = try await get(
                    path: "/3/tv/\(resolvedID)",
                    query: ["language": Self.language],
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/tv/\(resolvedID)/images",
                    query: ["include_image_language": "fr,en,null"],
                    token: token
                )
                let seasonPosters = Self.seasonPosterMap(from: detail.seasons)
                let display = TMDBDisplay(
                    title: nonEmpty(detail.name),
                    overview: nonEmpty(detail.overview),
                    tagline: nonEmpty(detail.tagline),
                    status: Self.seriesStatus(detail.status),
                    posterURL: Self.imageURL(detail.poster_path ?? images.posters?.first?.file_path, size: "w500"),
                    backdropURL: Self.imageURL(detail.backdrop_path ?? images.backdrops?.first?.file_path, size: "w1280"),
                    logoURL: Self.imageURL(images.logos?.first?.file_path, size: "w500"),
                    year: detail.first_air_date.flatMap { Int($0.prefix(4)) },
                    runtimeMinutes: detail.episode_run_time?.first,
                    genres: detail.genres?.map(\.name).filter { !$0.isEmpty },
                    rating: detail.vote_average.flatMap { $0 > 0 ? $0 : nil },
                    tmdbID: resolvedID,
                    seasonPosterURLs: seasonPosters.isEmpty ? nil : seasonPosters
                )
                store(key, display)
                return display
            } else {
                let detail: MovieDetail = try await get(
                    path: "/3/movie/\(resolvedID)",
                    query: ["language": Self.language],
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/movie/\(resolvedID)/images",
                    query: ["include_image_language": "fr,en,null"],
                    token: token
                )
                let display = TMDBDisplay(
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
                    tmdbID: resolvedID
                )
                store(key, display)
                return display
            }
        } catch {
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
            return []
        }
    }

    public func seasonPosters(stremioID: String) async -> [Int: URL] {
        // v2 : complète via `/season/{n}/images` (v1 = poster_path seul, souvent incomplet).
        let cacheKey = "v2:\(stremioID.lowercased())"
        if let hit = lock.withLock({ seasonPosterMemory[cacheKey] }) { return hit }
        guard let display = await enrich(stremioID: stremioID, type: "series"),
              let tmdbID = display.tmdbID,
              let token = tokenProvider(), !token.isEmpty
        else { return [:] }

        var map = display.seasonPosterURLs ?? [:]
        do {
            // Sans `language` : plus de `poster_path` saison que sous fr-FR.
            let detail: TVDetail = try await get(
                path: "/3/tv/\(tmdbID)",
                query: [:],
                token: token
            )
            for (number, url) in Self.seasonPosterMap(from: detail.seasons) {
                map[number] = url
            }

            let missing = (detail.seasons ?? []).compactMap { season -> Int? in
                guard let number = season.season_number, map[number] == nil else { return nil }
                return number
            }
            if !missing.isEmpty {
                await withTaskGroup(of: (Int, URL?).self) { group in
                    for number in missing {
                        group.addTask {
                            do {
                                let images: ImagesResponse = try await self.get(
                                    path: "/3/tv/\(tmdbID)/season/\(number)/images",
                                    query: ["include_image_language": "fr,en,null"],
                                    token: token
                                )
                                let path = Self.preferredSeasonPosterPath(from: images.posters)
                                return (number, Self.imageURL(path, size: "w500"))
                            } catch {
                                return (number, nil)
                            }
                        }
                    }
                    for await (number, url) in group {
                        if let url { map[number] = url }
                    }
                }
            }

            lock.withLock { seasonPosterMemory[cacheKey] = map }
            return map
        } catch {
            lock.withLock { seasonPosterMemory[cacheKey] = map }
            return map
        }
    }

    private static func seasonPosterMap(from seasons: [TVSeason]?) -> [Int: URL] {
        var map: [Int: URL] = [:]
        for season in seasons ?? [] {
            guard let number = season.season_number,
                  let url = imageURL(season.poster_path, size: "w500")
            else { continue }
            map[number] = url
        }
        return map
    }

    /// fr → en → null → autres, puis `vote_average` décroissant.
    private static func preferredSeasonPosterPath(from posters: [ImageHit]?) -> String? {
        guard let posters, !posters.isEmpty else { return nil }
        func languageRank(_ iso: String?) -> Int {
            switch iso {
            case "fr": return 0
            case "en": return 1
            case .none: return 2
            default: return 3
            }
        }
        return posters
            .filter { hit in
                let path = hit.file_path?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return !path.isEmpty
            }
            .sorted { a, b in
                let ra = languageRank(a.iso_639_1)
                let rb = languageRank(b.iso_639_1)
                if ra != rb { return ra < rb }
                return (a.vote_average ?? 0) > (b.vote_average ?? 0)
            }
            .first?
            .file_path
    }

    /// `tt…` only — kitsu/mal/etc. are skipped (annexe C).
    public static func imdbID(from stremioID: String) -> String? {
        let root = stremioID.split(separator: ":").first.map(String.init) ?? stremioID
        guard root.lowercased().hasPrefix("tt"), root.count > 2 else { return nil }
        return root
    }

    /// `tmdb:550` (et variante avec saison/épisode).
    public static func tmdbID(from stremioID: String) -> Int? {
        let parts = stremioID.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "tmdb", let id = Int(parts[1]), id > 0 else {
            return nil
        }
        return id
    }

    public static func imageURL(_ path: String?, size: String) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        let cleaned = path.hasPrefix("/") ? path : "/" + path
        return URL(string: imageBase + size + cleaned)
    }

    /// Jellyfin-style status for the detail facts line (`Continuing` / `Ended`).
    public static func seriesStatus(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        switch raw {
        case "Ended", "Canceled": return "Ended"
        case "Returning Series", "In Production", "Planned", "Pilot": return "Continuing"
        default: return nil
        }
    }

    // MARK: - Cache / HTTP

    private func cached(_ key: String) -> TMDBDisplay? {
        if let hit = lock.withLock({ memory[key] }) {
            return hit
        }
        guard let file = diskFile(key),
              let data = try? Data(contentsOf: file),
              let display = try? JSONDecoder().decode(TMDBDisplay.self, from: data)
        else { return nil }
        lock.withLock { memory[key] = display }
        return display
    }

    private func store(_ key: String, _ display: TMDBDisplay) {
        lock.withLock { memory[key] = display }
        if let file = diskFile(key), let data = try? JSONEncoder().encode(display) {
            try? data.write(to: file, options: .atomic)
        }
    }

    private func diskFile(_ key: String) -> URL? {
        guard let diskDir else { return nil }
        let name = Data(key.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return diskDir.appendingPathComponent(name + ".json")
    }

    private func get<T: Decodable>(path: String, query: [String: String], token: String) async throws -> T {
        var components = URLComponents(url: Self.apiBase, resolvingAgainstBaseURL: false)!
        components.percentEncodedPath = path
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw StremioAPIError(message: "URL TMDB invalide") }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw StremioAPIError(message: "TMDB (\(status))", code: status)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - DTOs

    private struct FindResponse: Decodable {
        var movie_results: [FindHit]?
        var tv_results: [FindHit]?
    }

    private struct FindHit: Decodable { var id: Int }

    private struct Genre: Decodable { var name: String }

    private struct MovieDetail: Decodable {
        var title: String?
        var overview: String?
        var tagline: String?
        var poster_path: String?
        var backdrop_path: String?
        var release_date: String?
        var runtime: Int?
        var genres: [Genre]?
        var vote_average: Double?
    }

    private struct TVDetail: Decodable {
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
        var seasons: [TVSeason]?
    }

    private struct TVSeason: Decodable {
        var season_number: Int?
        var poster_path: String?
    }

    private struct SeasonDetail: Decodable {
        var poster_path: String?
        var episodes: [SeasonEpisode]?
    }

    private struct SeasonEpisode: Decodable {
        var episode_number: Int?
        var name: String?
        var overview: String?
        var still_path: String?
        var runtime: Int?
    }

    private struct ImagesResponse: Decodable {
        var posters: [ImageHit]?
        var backdrops: [ImageHit]?
        var logos: [ImageHit]?
    }

    private struct ImageHit: Decodable {
        var file_path: String?
        var iso_639_1: String?
        var vote_average: Double?
    }
}
