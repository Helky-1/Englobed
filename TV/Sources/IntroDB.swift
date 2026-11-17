import Foundation
import StremioKit

/// Client lecture seule [IntroDB](https://introdb.app) — timestamps intro / recap / outro / post-crédits.
/// Pas d’auth pour GET `/segments`. Remplace les MediaSegments autrefois fournis par le serveur AIO/Jellyfin.
enum IntroDB {
    private static let base = URL(string: "https://api.introdb.app/segments")!
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    /// Segments skippables pour un titre Stremio (film ou épisode). Vide si pas d’IMDb ou hors ligne.
    static func segments(for item: MediaItem) async -> [MediaSegment] {
        guard let query = Query(item: item) else { return [] }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return [] }
        components.queryItems = query.items
        guard let url = components.url else { return [] }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            let decoded = try JSONDecoder().decode(Payload.self, from: data)
            return decoded.mediaSegments
        } catch {
            AppLog.warn("introdb", "lookup failed: \(AppLog.redact(error.localizedDescription))")
            return []
        }
    }

    // MARK: - Query

    struct Query {
        let imdbID: String
        let isMovie: Bool
        let season: Int?
        let episode: Int?

        var items: [URLQueryItem] {
            var list = [URLQueryItem(name: "imdb_id", value: imdbID)]
            if isMovie {
                list.append(URLQueryItem(name: "is_movie", value: "true"))
            } else if let season, let episode {
                list.append(URLQueryItem(name: "season", value: String(season)))
                list.append(URLQueryItem(name: "episode", value: String(episode)))
            }
            return list
        }

        init?(item: MediaItem) {
            guard let imdb = Self.resolveIMDb(item) else { return nil }
            imdbID = imdb
            if item.isMovie {
                isMovie = true
                season = nil
                episode = nil
                return
            }
            guard item.isEpisode else { return nil }
            let season = item.parentIndexNumber
                ?? WatchedBitfield.seasonEpisode(from: item.stremioID)?.season
            let episode = item.indexNumber
                ?? WatchedBitfield.seasonEpisode(from: item.stremioID)?.episode
            guard let season, let episode, season >= 1, episode >= 1 else { return nil }
            isMovie = false
            self.season = season
            self.episode = episode
        }

        private static func resolveIMDb(_ item: MediaItem) -> String? {
            let fromProviders = item.providerIds?.first {
                ["imdb", "imdbid"].contains($0.key.lowercased()) && !$0.value.isEmpty
            }?.value
            let candidates: [String?] = [
                fromProviders,
                LiveTMDBService.imdbID(from: item.stremioID),
                item.seriesId.flatMap { LiveTMDBService.imdbID(from: $0) },
                item.seriesId.map { StremioMeta.seriesID(fromEpisodeID: $0) }
                    .flatMap { LiveTMDBService.imdbID(from: $0) },
            ]
            for raw in candidates {
                if let normalized = normalize(raw) { return normalized }
            }
            return nil
        }

        /// IntroDB attend `tt` + 7–8 chiffres.
        private static func normalize(_ raw: String?) -> String? {
            guard let raw else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let root = trimmed.split(separator: ":").first.map(String.init) ?? trimmed
            let lower = root.lowercased()
            guard lower.range(of: #"^tt[0-9]{7,8}$"#, options: .regularExpression) != nil else { return nil }
            return lower
        }
    }

    // MARK: - Decode

    private struct Payload: Decodable {
        var intro: Segment?
        var recap: Segment?
        var outro: Segment?
        var postCredits: Segment?

        enum CodingKeys: String, CodingKey {
            case intro, recap, outro
            case postCredits = "post_credits"
        }

        var mediaSegments: [MediaSegment] {
            [
                intro.map { MediaSegment(type: "Intro", start: $0.start, end: $0.end) },
                recap.map { MediaSegment(type: "Recap", start: $0.start, end: $0.end) },
                outro.map { MediaSegment(type: "Outro", start: $0.start, end: $0.end) },
                // post_credits → Preview (libellés skip déjà présents dans le player).
                postCredits.map { MediaSegment(type: "Preview", start: $0.start, end: $0.end) },
            ].compactMap { $0 }.filter { $0.end > $0.start }
        }
    }

    private struct Segment: Decodable {
        var startSec: Double?
        var endSec: Double?
        var startMs: Double?
        var endMs: Double?

        enum CodingKeys: String, CodingKey {
            case startSec = "start_sec"
            case endSec = "end_sec"
            case startMs = "start_ms"
            case endMs = "end_ms"
        }

        var start: Double { startSec ?? ((startMs ?? 0) / 1000) }
        var end: Double { endSec ?? ((endMs ?? 0) / 1000) }
    }
}
