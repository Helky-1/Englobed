import EnglobeDCore
import Foundation

extension PlayerModel {
    func isAnime() -> Bool {
        guard !isLive else { return false }
        let override = Self.storedAnimeOverride(for: request.item)
        return request.item.animeClassification(manualOverride: override).isAnime
    }

    private static func storedAnimeOverride(for item: MediaItem) -> Bool? {
        let custom = Preferences.dictionary(.englobedPrefsCustom) as? [String: String] ?? [:]
        for id in [item.seriesId, item.externalId, item.id].compactMap({ $0 }) {
            guard let key = AnimeClassificationPolicy.overrideKey(for: id) else { continue }
            if let value = custom[key], let override = AnimeClassificationPolicy.overrideValue(value) {
                return override
            }
        }
        return nil
    }
}
