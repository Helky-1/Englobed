import Foundation

public enum AnimeClassificationPolicy {
    public static func classify(_ metadata: AnimeMetadata) -> AnimeClassification {
        if let override = metadata.manualOverride {
            return override ? .anime : .notAnime
        }
        if hasStrongAnimeID(metadata) {
            return .anime
        }

        let labels = Set((metadata.genres + metadata.tags).map { normalized($0) })
        let mediaType = normalized(metadata.mediaType)
        if labels.contains("anime") || mediaType == "anime" {
            return .anime
        }

        if labels.contains("animation") || mediaType == "animation" {
            let japaneseCountry = ["jp", "jpn", "japan"].contains(normalized(metadata.originCountry))
            let japaneseLanguage = ["ja", "jpn", "japanese"].contains(normalized(metadata.originalLanguage))
            return japaneseCountry || japaneseLanguage ? .anime : .unknown
        }

        if labels.isEmpty, mediaType.isEmpty, metadata.providerIDs.isEmpty,
           metadata.ids.allSatisfy({ normalized($0).isEmpty }) {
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
        let prefixes = ["anilist:", "kitsu:", "mal:", "myanimelist:", "anidb:"]
        for id in metadata.ids.map({ normalized($0) }) {
            for prefix in prefixes where id.hasPrefix(prefix) && id.count > prefix.count {
                return true
            }
        }
        let providerKeys = Set(metadata.providerIDs.compactMap { key, value in
            normalized(value).isEmpty ? nil : normalized(key)
        })
        return !providerKeys.isDisjoint(with: ["anilist", "kitsu", "mal", "myanimelist", "anidb"])
    }

    private static func normalized(_ value: String?) -> String {
        guard let value else { return "" }
        return value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
    }
}
