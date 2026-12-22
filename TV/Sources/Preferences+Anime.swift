import EnglobeDCore

extension Preferences {
    func animeUpscalingOverride(for item: MediaItem) -> Bool? {
        for key in Self.animeOverrideKeys(for: item) {
            if let value = custom[key], let override = AnimeClassificationPolicy.overrideValue(value) {
                return override
            }
        }
        return nil
    }

    @discardableResult
    func setAnimeUpscalingOverride(_ value: Bool, for item: MediaItem) -> Bool {
        let keys = Self.animeOverrideKeys(for: item)
        guard let key = keys.first(where: { custom[$0] != nil }) ?? keys.first else { return false }
        set(key, value ? "1" : "0", fallback: "")
        return true
    }

    private static func animeOverrideKeys(for item: MediaItem) -> [String] {
        var keys: [String] = []
        for id in [item.seriesId, item.externalId, item.id].compactMap({ $0 }) {
            guard let key = AnimeClassificationPolicy.overrideKey(for: id), !keys.contains(key) else { continue }
            keys.append(key)
        }
        return keys
    }
}
