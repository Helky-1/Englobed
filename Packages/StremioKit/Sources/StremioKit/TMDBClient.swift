import Foundation

/// Enrichissement d’affichage FR via TMDB (annexe C). Les ids Stremio restent la référence.
public struct TMDBDisplay: Hashable, Sendable, Codable {
    public var title: String?
    public var overview: String?
    public var posterURL: URL?
    public var backdropURL: URL?
    public var logoURL: URL?
    public var year: Int?
    public var runtimeMinutes: Int?
    public var genres: [String]?
    /// Note utilisateurs TMDB (`vote_average`), échelle 0–10 — même usage que `Item.communityRating`.
    public var rating: Double?

    public init(
        title: String? = nil,
        overview: String? = nil,
        posterURL: URL? = nil,
        backdropURL: URL? = nil,
        logoURL: URL? = nil,
        year: Int? = nil,
        runtimeMinutes: Int? = nil,
        genres: [String]? = nil,
        rating: Double? = nil
    ) {
        self.title = title
        self.overview = overview
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.logoURL = logoURL
        self.year = year
        self.runtimeMinutes = runtimeMinutes
        self.genres = genres
        self.rating = rating
    }
}

public protocol TMDBService: Sendable {
    func enrich(stremioID: String, type: String) async -> TMDBDisplay?
}

public final class LiveTMDBService: TMDBService, @unchecked Sendable {
    public static let imageBase = "https://image.tmdb.org/t/p/"
    public static let apiBase = URL(string: "https://api.themoviedb.org")!

    private let tokenProvider: @Sendable () -> String?
    private let session: URLSession
    private let lock = NSLock()
    private var memory: [String: TMDBDisplay] = [:]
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
        let imdb = Self.imdbID(from: stremioID)
        guard let imdb else { return nil }
        let key = "\(type.lowercased()):\(imdb)"
        if let cached = cached(key) { return cached }
        guard let token = tokenProvider(), !token.isEmpty else { return nil }

        do {
            let find: FindResponse = try await get(
                path: "/3/find/\(imdb)",
                query: ["external_source": "imdb_id", "language": "fr-FR"],
                token: token
            )
            let mediaType = type.lowercased() == "series" ? "tv" : "movie"
            let tmdbID: Int?
            if mediaType == "tv" {
                tmdbID = find.tv_results?.first?.id
            } else {
                tmdbID = find.movie_results?.first?.id
            }
            guard let tmdbID else { return nil }

            if mediaType == "tv" {
                let detail: TVDetail = try await get(
                    path: "/3/tv/\(tmdbID)",
                    query: ["language": "fr-FR"],
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/tv/\(tmdbID)/images",
                    query: ["include_image_language": "fr,en,null"],
                    token: token
                )
                let display = TMDBDisplay(
                    title: detail.name,
                    overview: detail.overview,
                    posterURL: Self.imageURL(detail.poster_path ?? images.posters?.first?.file_path, size: "w500"),
                    backdropURL: Self.imageURL(detail.backdrop_path ?? images.backdrops?.first?.file_path, size: "w1280"),
                    logoURL: Self.imageURL(images.logos?.first?.file_path, size: "w500"),
                    year: detail.first_air_date.flatMap { Int($0.prefix(4)) },
                    runtimeMinutes: detail.episode_run_time?.first,
                    genres: detail.genres?.map(\.name),
                    rating: detail.vote_average.flatMap { $0 > 0 ? $0 : nil }
                )
                store(key, display)
                return display
            } else {
                let detail: MovieDetail = try await get(
                    path: "/3/movie/\(tmdbID)",
                    query: ["language": "fr-FR"],
                    token: token
                )
                let images: ImagesResponse = try await get(
                    path: "/3/movie/\(tmdbID)/images",
                    query: ["include_image_language": "fr,en,null"],
                    token: token
                )
                let display = TMDBDisplay(
                    title: detail.title,
                    overview: detail.overview,
                    posterURL: Self.imageURL(detail.poster_path ?? images.posters?.first?.file_path, size: "w500"),
                    backdropURL: Self.imageURL(detail.backdrop_path ?? images.backdrops?.first?.file_path, size: "w1280"),
                    logoURL: Self.imageURL(images.logos?.first?.file_path, size: "w500"),
                    year: detail.release_date.flatMap { Int($0.prefix(4)) },
                    runtimeMinutes: detail.runtime,
                    genres: detail.genres?.map(\.name),
                    rating: detail.vote_average.flatMap { $0 > 0 ? $0 : nil }
                )
                store(key, display)
                return display
            }
        } catch {
            return nil
        }
    }

    /// `tt…` only — kitsu/mal/etc. are skipped (annexe C).
    public static func imdbID(from stremioID: String) -> String? {
        let root = stremioID.split(separator: ":").first.map(String.init) ?? stremioID
        guard root.lowercased().hasPrefix("tt"), root.count > 2 else { return nil }
        return root
    }

    public static func imageURL(_ path: String?, size: String) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        let cleaned = path.hasPrefix("/") ? path : "/" + path
        return URL(string: imageBase + size + cleaned)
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
        var poster_path: String?
        var backdrop_path: String?
        var first_air_date: String?
        var episode_run_time: [Int]?
        var genres: [Genre]?
        var vote_average: Double?
    }

    private struct ImagesResponse: Decodable {
        var posters: [ImageHit]?
        var backdrops: [ImageHit]?
        var logos: [ImageHit]?
    }

    private struct ImageHit: Decodable {
        var file_path: String?
    }
}
