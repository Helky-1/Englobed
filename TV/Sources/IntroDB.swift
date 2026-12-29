import EnglobeDCore
import Foundation
import StremioKit

/// Client lecture seule [IntroDB](https://introdb.app) — timestamps intro / recap / outro / post-crédits.
/// Logique réseau/cache/validation dans `EnglobeDCore` (testable via `swift test`).
enum IntroDB {
    private static let client: IntroDBClient = {
        let c = IntroDBClient.shared
        Task {
            await c.setLog { message in
                if message.contains(" warn ") {
                    AppLog.warn("introdb", message)
                } else {
                    AppLog.info("introdb", message)
                }
            }
        }
        return c
    }()

    /// Décalage interne (pas d’UI) — logo studio / drift source.
    static var introOffset: Double {
        get { IntroDBValidate.introOffset }
        set { IntroDBValidate.introOffset = newValue }
    }

    /// Segments skippables pour un titre Stremio. Vide si pas d’IMDb / hors ligne / erreur.
    /// Ne bloque jamais le démarrage du flux (appeler en parallèle).
    static func segments(for item: MediaItem, duration: Double? = nil) async -> [MediaSegment] {
        guard let query = await query(for: item) else { return [] }
        do {
            let outcome = try await client.fetch(query, duration: duration)
            return outcome.segments.map { MediaSegment(type: $0.type, start: $0.start, end: $0.end) }
        } catch {
            return []
        }
    }

    /// Précharge dès le choix film/épisode (avant ouverture lecteur).
    static func prefetch(for item: MediaItem) {
        guard !item.isChannel, !item.isStremioLive, !item.isTwitchStream, !item.isYouTubeVideo else { return }
        Task {
            guard let query = await query(for: item) else { return }
            await client.prefetch(query)
        }
    }

    /// Précharge l’épisode suivant (lecture > 70 %).
    static func prefetchNext(_ item: MediaItem?) {
        guard let item else { return }
        prefetch(for: item)
    }

    /// Annule les requêtes en vol (changement de contenu / fermeture).
    static func cancelInFlight(keeping item: MediaItem? = nil) {
        Task {
            var keys = Set<String>()
            if let item, let query = await query(for: item) {
                keys.insert(query.cacheKey)
            }
            await client.cancelInFlight(keeping: keys)
        }
    }

    static func statsSummary() async -> String {
        await client.stats().summary
    }

    /// Vide le cache IntroDB (mémoire + disque).
    static func clearCache() async {
        await client.clearCache()
    }

    // MARK: - Query / IMDb

    static func query(for item: MediaItem) async -> IntroDBQuery? {
        guard let imdb = await resolveIMDb(item) else { return nil }
        return IntroDBQueryResolve.makeQuery(
            imdbID: imdb,
            isMovie: item.isMovie,
            isEpisode: item.isEpisode,
            parentIndex: item.parentIndexNumber,
            index: item.indexNumber,
            videoID: item.stremioID
        )
    }

    /// Couvre `tt…`, `tt…:S:E`, providerIds, et tmdb/kitsu/mal via TMDB si jeton présent.
    static func resolveIMDb(_ item: MediaItem) async -> String? {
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
            if let normalized = IntroDBQueryResolve.normalizeIMDb(raw) { return normalized }
        }

        // tmdb: / kitsu: / mal: sans IMDb — résolution TMDB optionnelle.
        let ids = [item.stremioID, item.seriesId, item.seriesId.map { StremioMeta.seriesID(fromEpisodeID: $0) }]
            .compactMap { $0 }
        for id in ids {
            if let resolved = await resolveExternalIMDb(id: id, preferTV: item.isEpisode || item.isSeries) {
                return resolved
            }
        }
        return nil
    }

    private static func resolveExternalIMDb(id: String, preferTV: Bool) async -> String? {
        let cacheKey = "ext:\(id)"
        if case .hit(let cached) = await client.cachedIMDbResolution(for: cacheKey) {
            return cached
        }
        guard let kind = IntroDBQueryResolve.externalKind(from: id) else {
            await client.storeIMDbResolution(for: cacheKey, imdb: nil)
            return nil
        }
        guard let token = TMDBKeychain.token, !token.isEmpty else {
            return nil
        }

        let imdb: String?
        switch kind.0 {
        case .tmdb:
            guard let tmdbID = Int(kind.1), tmdbID > 0 else {
                await client.storeIMDbResolution(for: cacheKey, imdb: nil)
                return nil
            }
            imdb = await fetchTMDBExternalIMDb(tmdbID: tmdbID, tv: preferTV, token: token)
        case .kitsu, .mal:
            // Pas de source TMDB fiable pour kitsu/mal sans mapping — nil sans erreur.
            imdb = nil
        }
        await client.storeIMDbResolution(for: cacheKey, imdb: imdb)
        return imdb
    }

    private static func fetchTMDBExternalIMDb(tmdbID: Int, tv: Bool, token: String) async -> String? {
        let media = tv ? "tv" : "movie"
        var components = URLComponents(url: LiveTMDBService.apiBase, resolvingAgainstBaseURL: false)!
        components.percentEncodedPath = "/3/\(media)/\(tmdbID)/external_ids"
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 8
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            struct Ext: Decodable { var imdb_id: String? }
            let decoded = try JSONDecoder().decode(Ext.self, from: data)
            return IntroDBQueryResolve.normalizeIMDb(decoded.imdb_id)
        } catch {
            return nil
        }
    }
}
