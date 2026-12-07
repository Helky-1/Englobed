import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension LiveTMDBService {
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

    static func seasonPosterMap(from seasons: [TVSeason]?) -> [Int: URL] {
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

    static func preferredSeasonPosterPath(from posters: [ImageHit]?) -> String? {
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
}
