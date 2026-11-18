import Foundation

/// Résolution d’identifiants IMDb / saison-épisode pour IntroDB (pure, sans réseau).
public enum IntroDBQueryResolve {
    /// Préfixe id Stremio / provider sans IMDb direct.
    public enum ExternalKind: String, Sendable {
        case tmdb, kitsu, mal
    }

    /// Normalise `tt1234567`, `tt1234567:1:2`, valeurs provider.
    public static func normalizeIMDb(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let root = trimmed.split(separator: ":").first.map(String.init) ?? trimmed
        let lower = root.lowercased()
        guard lower.range(of: #"^tt[0-9]{7,8}$"#, options: .regularExpression) != nil else { return nil }
        return lower
    }

    /// Extrait un IMDb depuis un id Stremio (`tt…`, `tt…:S:E`).
    public static func imdbFromStremioID(_ id: String?) -> String? {
        normalizeIMDb(id)
    }

    public static func externalKind(from id: String) -> (ExternalKind, String)? {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else { return nil }
        let head = parts[0].lowercased()
        let value = parts[1]
        guard !value.isEmpty else { return nil }
        switch head {
        case "tmdb": return (.tmdb, value)
        case "kitsu": return (.kitsu, value)
        case "mal", "myanimelist": return (.mal, value)
        default: return nil
        }
    }

    /// TMDB numeric id depuis `tmdb:550` / `tmdb:550:1:2`.
    public static func tmdbNumericID(from id: String) -> Int? {
        guard let kind = externalKind(from: id), kind.0 == .tmdb, let n = Int(kind.1), n > 0 else { return nil }
        return n
    }

    public struct EpisodeRef: Equatable, Sendable {
        public var season: Int
        public var episode: Int
        public init(season: Int, episode: Int) {
            self.season = season
            self.episode = episode
        }
    }

    /// Saison/épisode cohérents : saison 0 refusée ; bornes anti-numérotation absolue anime.
    public static func episodeRef(
        parentIndex: Int?,
        index: Int?,
        fromVideoID videoID: String?
    ) -> EpisodeRef? {
        let fromID: EpisodeRef? = {
            guard let videoID else { return nil }
            let parts = videoID.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2,
                  let episode = Int(parts[parts.count - 1]),
                  let season = Int(parts[parts.count - 2])
            else { return nil }
            return EpisodeRef(season: season, episode: episode)
        }()

        let season = parentIndex ?? fromID?.season
        let episode = index ?? fromID?.episode
        guard let season, let episode else { return nil }

        // Spéciaux / doute : pas de requête plutôt qu’un mauvais segment.
        guard season >= 1, season <= 50, episode >= 1, episode <= 2000 else { return nil }

        // Id seul avec saison absurde (souvent confusion absolute) → refuser.
        if parentIndex == nil, index == nil, let fromID, fromID.season > 40 {
            return nil
        }
        return EpisodeRef(season: season, episode: episode)
    }

    /// Construit une query film/épisode si IMDb + S/E valides.
    public static func makeQuery(
        imdbID: String?,
        isMovie: Bool,
        isEpisode: Bool,
        parentIndex: Int?,
        index: Int?,
        videoID: String?
    ) -> IntroDBQuery? {
        guard let imdb = normalizeIMDb(imdbID) else { return nil }
        if isMovie {
            return IntroDBQuery(imdbID: imdb, isMovie: true)
        }
        guard isEpisode, let ep = episodeRef(parentIndex: parentIndex, index: index, fromVideoID: videoID) else {
            return nil
        }
        return IntroDBQuery(imdbID: imdb, isMovie: false, season: ep.season, episode: ep.episode)
    }
}
