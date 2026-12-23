import Foundation

public enum AnimeClassificationPolicy {
    /// Labels qui identifient directement un anime, quelle que soit l'origine.
    private static let directAnimeLabels: Set<String> = [
        "anime", "animé", "anime series", "anime film", "anime movie",
        "japanese animation", "japan animation", "japanese anime",
    ]

    /// Studios d'animation japonaise reconnus comme preuve forte.
    private static let animeStudios: Set<String> = [
        "ghibli", "studio ghibli", "toei", "toei animation", "sunrise", "bandai namco",
        "madhouse", "bones", "wit studio", "kyoto animation", "kyoani", "ufotable",
        "trigger", "studio trigger", "pierrot", "studio pierrot", "tms entertainment",
        "tokyo movie shinsha", "nippon animation", "gaeco", "gainax", "studio gainax",
        "khara", "studio khara", "shaft", "studio shaft", "a-1 pictures", "a1 pictures",
        "cloverworks", "studio deen", "j.c.staff", "jcstaff", "production i.g",
        "production ig", "ig portrait", "white fox", "studio white fox", "david production",
        "studio bind", "bind", "liden films", "lidenfilms", "8bit", "studio 8bit",
        "feel", "studio feel", "axe", "studio axe", "passione", "studio passione",
        "mappa", "studio mappa", "orange", "studio orange", "cygames pictures",
        "polyphony digital", "nomad", "studio nomad", "genco", "studio genco",
        "tms", "doga kobo", "studio doga kobo", "lay-duce", "studio lay-duce",
        "okuruto noboru", "studio okuruto noboru", "ekachi epika", "studio ekachi epika",
        "cloud hearts", "studio cloud hearts", "trinity", "studio trinity",
    ]

    /// Mots-clés dans le titre qui suggèrent fortement un anime.
    private static let titleAnimeKeywords: Set<String> = [
        "anime", "animé", "manga", "otaku", "kawaii", "senpai", "kouhai",
        "shonen", "shoujo", "seinen", "josei", "isekai", "mecha", "kaiju",
    ]

    public static func classify(_ metadata: AnimeMetadata) -> AnimeClassification {
        if let override = metadata.manualOverride {
            return override ? .anime : .notAnime
        }
        if hasStrongAnimeID(metadata) {
            return .anime
        }

        let labels = Set((metadata.genres + metadata.tags).map { normalized($0) })
        let mediaType = normalized(metadata.mediaType)
        let studios = Set(metadata.studios.map { normalized($0) })
        let title = normalized(metadata.name)

        // 1. Label direct « anime » / « animé » / type « anime »
        if labels.contains("anime") || labels.contains("animé") || mediaType == "anime" {
            return .anime
        }
        if labels.contains(where: { directAnimeLabels.contains($0) }) {
            return .anime
        }

        // 2. Studio d'animation japonaise reconnu
        if studios.contains(where: { animeStudios.contains($0) }) {
            return .anime
        }

        // 3. « animation » + origine/language japonais
        if labels.contains("animation") || mediaType == "animation" {
            let japaneseCountry = ["jp", "jpn", "japan"].contains(normalized(metadata.originCountry))
            let japaneseLanguage = ["ja", "jpn", "japanese"].contains(normalized(metadata.originalLanguage))
            if japaneseCountry || japaneseLanguage {
                return .anime
            }
            // Animation non japonaise : unknown sauf si le titre trahit un anime
            if titleContainsAnimeKeyword(title) {
                return .anime
            }
            return .unknown
        }

        // 4. Titre avec mot-clé anime + indices japonais
        if titleContainsAnimeKeyword(title) {
            let japaneseCountry = ["jp", "jpn", "japan"].contains(normalized(metadata.originCountry))
            let japaneseLanguage = ["ja", "jpn", "japanese"].contains(normalized(metadata.originalLanguage))
            if japaneseCountry || japaneseLanguage || labels.contains("animation") {
                return .anime
            }
        }

        if labels.isEmpty, mediaType.isEmpty, metadata.providerIDs.isEmpty,
           metadata.ids.allSatisfy({ normalized($0).isEmpty }),
           studios.isEmpty, title.isEmpty {
            return .unknown
        }
        return .notAnime
    }

    public static func overrideKey(for id: String) -> String? {
        let normalizedID = normalized(id)
        guard !normalizedID.isEmpty else { return nil }
        return "anime.override.\(normalizedID)"
    }

    public static func overrideValue(_ rawValue: String?) -> Bool? {
        switch normalized(rawValue) {
        case "1": return true
        case "0": return false
        default: return nil
        }
    }

    private static func hasStrongAnimeID(_ metadata: AnimeMetadata) -> Bool {
        let prefixes = ["anilist:", "kitsu:", "mal:", "myanimelist:", "anidb:", "anisearch:", "anime-planet:"]
        for id in metadata.ids.map({ normalized($0) }) {
            for prefix in prefixes where id.hasPrefix(prefix) && id.count > prefix.count {
                return true
            }
        }
        let providerKeys = Set(metadata.providerIDs.compactMap { key, value in
            normalized(value).isEmpty ? nil : normalized(key)
        })
        return !providerKeys.isDisjoint(with: [
            "anilist", "kitsu", "mal", "myanimelist", "anidb", "anisearch", "anime-planet", "animeplanet",
        ])
    }

    private static func titleContainsAnimeKeyword(_ normalizedTitle: String) -> Bool {
        guard !normalizedTitle.isEmpty else { return false }
        let words = Set(normalizedTitle.split(whereSeparator: { $0 == " " || $0 == ":" || $0 == "-" || $0 == "'" }).map(String.init))
        return !words.isDisjoint(with: titleAnimeKeywords)
    }

    private static func normalized(_ value: String?) -> String {
        guard let value else { return "" }
        return value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
    }
}
