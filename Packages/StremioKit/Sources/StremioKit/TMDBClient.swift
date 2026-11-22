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
    /// Cartes saison ~112×168 pt — w342 suffit sur Apple TV 4K.
    public static let seasonPosterSize = "w342"
    private static let language = "fr-FR"
    private static let enrichCachePrefix = "v9"
    private static let seasonCachePrefix = "seasonPosters:v1"

    private let tokenProvider: @Sendable () -> String?
    private let session: URLSession
    private let lock = NSLock()
    private var memory: [String: TMDBDisplay] = [:]
    private var episodeMemory: [String: [TMDBEpisodeDisplay]] = [:]
    /// Cache posters par id TMDB (pas de trou figé après erreur réseau).
    private var seasonPosterMemory: [Int: [Int: URL]] = [:]
    private var lastErrorMessage: String?
    private let diskDir: URL?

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
                    seasonPosterURLs: seasonPosters.isEmpty ? nil : seasonPosters
                )
                storeDisplay(key, display)
                clearError()
                return display
            } else {
                let detail: MovieDetail = try await get(
                    path: "/3/movie/\(resolvedID)",
                    query: ["language": Self.language],
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/movie/\(resolvedID)/images",
                    query: Self.seriesImageQuery,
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
    private func fetchSeasonPoster(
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

    private func resolveTMDBID(stremioID: String, mediaType: String) async -> Int? {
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

    // MARK: - Helpers publics (tests / UI)

    /// Images série/film : `include_image_language` sans filtre `language` strict.
    static var seriesImageQuery: [String: String] {
        ["include_image_language": "fr,en,null"]
    }

    /// `/season/{n}/images` : include_image_language (pas de `language` qui vide posters[]).
    static var seasonImagesQuery: [String: String] {
        ["include_image_language": "fr,en,null"]
    }

    /// Ancien nom — redirige vers la query série (rétrocompat).
    static var imageLanguageQuery: [String: String] { seriesImageQuery }

    static func coalesceSeasonPosterPath(imagesPath: String?, detailPosterPath: String?) -> String? {
        let fromImages = imagesPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !fromImages.isEmpty { return fromImages }
        let fromDetail = detailPosterPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return fromDetail.isEmpty ? nil : fromDetail
    }

    /// Saisons dont `poster_path` est absent → candidats `/images`.
    static func seasonsMissingPoster(paths: [(season: Int, posterPath: String?)]) -> [Int] {
        paths.compactMap { row in
            let trimmed = row.posterPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? row.season : nil
        }
    }

    /// Alias tests : saisons absentes de `present`.
    static func missingSeasonNumbers(seasonNumbers: [Int], present: Set<Int>) -> [Int] {
        seasonNumbers.filter { !present.contains($0) }
    }

    /// Ne pas figer un trou réseau dans le cache.
    static func shouldPersistSeasonPosterCache(transportFailures: Int) -> Bool {
        transportFailures == 0
    }

    /// Fusion UI : poster saison TMDB > affiche série. Gère saison 0.
    public static func displaySeasonPosters(
        tmdbPosters: [Int: URL],
        stremioSeasonNumbers: [Int],
        seriesPoster: URL?
    ) -> [Int: URL] {
        var map: [Int: URL] = [:]
        for number in stremioSeasonNumbers {
            if let url = tmdbPosters[number] {
                map[number] = url
            } else if let seriesPoster {
                map[number] = seriesPoster
            }
        }
        return map
    }

    static func seasonPosterMap(paths: [(season: Int, posterPath: String?)]) -> [Int: URL] {
        var map: [Int: URL] = [:]
        for row in paths {
            guard let url = imageURL(row.posterPath, size: seasonPosterSize) else { continue }
            map[row.season] = url
        }
        return map
    }

    private static func seasonPosterMap(from seasons: [TVSeason]?) -> [Int: URL] {
        seasonPosterMap(paths: (seasons ?? []).compactMap { season in
            guard let number = season.season_number else { return nil }
            return (season: number, posterPath: season.poster_path)
        })
    }

    /// fr → en → null → autres, puis `vote_average` décroissant. Pas d’exclusion d’affiche série.
    static func preferredSeasonPosterPath(
        from posters: [(path: String?, language: String?, vote: Double?)]
    ) -> String? {
        guard !posters.isEmpty else { return nil }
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
                let path = hit.path?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return !path.isEmpty
            }
            .sorted { a, b in
                let ra = languageRank(a.language)
                let rb = languageRank(b.language)
                if ra != rb { return ra < rb }
                return (a.vote ?? 0) > (b.vote ?? 0)
            }
            .first?
            .path
    }

    private static func preferredSeasonPosterPath(from posters: [ImageHit]?) -> String? {
        preferredSeasonPosterPath(
            from: (posters ?? []).map {
                (path: $0.file_path, language: $0.iso_639_1, vote: $0.vote_average)
            }
        )
    }

    /// `/images` puis `poster_path` détail saison.
    static func resolveSeasonPosterPath(
        imagesPosters: [(path: String?, language: String?, vote: Double?)],
        seasonDetailPosterPath: String?
    ) -> String? {
        coalesceSeasonPosterPath(
            imagesPath: preferredSeasonPosterPath(from: imagesPosters),
            detailPosterPath: seasonDetailPosterPath
        )
    }

    private func recordError(_ message: String) {
        lock.withLock { lastErrorMessage = message }
    }

    private func clearError() {
        lock.withLock { lastErrorMessage = nil }
    }

    private func diag(_ message: String) {
        diagnosticLog?(message)
    }

    private static func describe(_ error: Error) -> String {
        if let api = error as? StremioAPIError {
            return api.errorDescription ?? "Erreur TMDB"
        }
        return error.localizedDescription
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

    /// Statut série pour la ligne de faits fiche (`Continuing` / `Ended`).
    public static func seriesStatus(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        switch raw {
        case "Ended", "Canceled": return "Ended"
        case "Returning Series", "In Production", "Planned", "Pilot": return "Continuing"
        default: return nil
        }
    }

    // MARK: - Cache / HTTP

    private func cachedDisplay(_ key: String) -> TMDBDisplay? {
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

    private func storeDisplay(_ key: String, _ display: TMDBDisplay) {
        lock.withLock { memory[key] = display }
        if let file = diskFile(key), let data = try? JSONEncoder().encode(display) {
            try? data.write(to: file, options: .atomic)
        }
    }

    private func cachedSeasonPosters(_ tmdbID: Int) -> [Int: URL]? {
        let key = "\(Self.seasonCachePrefix):\(tmdbID)"
        if let hit = lock.withLock({ seasonPosterMemory[tmdbID] }) {
            return hit
        }
        guard let file = diskFile(key),
              let data = try? Data(contentsOf: file),
              let map = try? JSONDecoder().decode([Int: URL].self, from: data)
        else { return nil }
        lock.withLock { seasonPosterMemory[tmdbID] = map }
        return map
    }

    private func storeSeasonPosters(_ tmdbID: Int, _ map: [Int: URL]) {
        lock.withLock { seasonPosterMemory[tmdbID] = map }
        let key = "\(Self.seasonCachePrefix):\(tmdbID)"
        if let file = diskFile(key), let data = try? JSONEncoder().encode(map) {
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
        components.queryItems = query.isEmpty
            ? nil
            : query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw StremioAPIError(message: "URL TMDB invalide") }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        diag("HTTP \(status) \(path)")
        guard (200..<300).contains(status) else {
            if status == 401 {
                throw StremioAPIError(
                    message: "jeton TMDB invalide : utiliser le Read Access Token v4, pas la clé API v3",
                    code: 401
                )
            }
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
