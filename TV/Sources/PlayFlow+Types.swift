import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

/// How Play picks a version: as the settings say, by listing them, or by starting the first.
enum PlayMode {
    case usual, list, straight
}

/// Something to play: an item, from where it would start. A show plays its next episode.
struct VersionChoice: Identifiable {
    let id = UUID()
    let item: Item
    let startMs: Double?
    var mode: PlayMode = .usual
    /// File d’attente optionnelle (épisodes suivants).
    var queue: [Item] = []
    var youTubeQueueHistory: [Item] = []
    var rememberYouTubeRecent = false
    var recordYouTubeHistory = false
    /// Ordre original réel de la file Music (LOT 4.7-1) : transmis au `PlayRequest`
    /// pour que le shuffle persistant ne soit pas appliqué une seconde fois.
    var musicOriginalQueueIDs: [String]? = nil
    var radio: YouTubeMusicRadioState? = nil
}

/// The version each title last played in, kept on this device, which resuming goes back to.
enum LastVersions {
    private static let limit = 500

    static func get(_ itemId: String) -> String? {
        Preferences.stringDictionary(.playbackLastVersions)[itemId]
    }

    static func set(_ itemId: String, _ source: MediaSource) {
        store(.playbackLastVersions, itemId, source.ownId)
        // Clé historique `playback.lastReleases` (inchangée) — fallback si l’id de version change.
        if let release = source.extra?.release { store(.playbackLastReleases, itemId, release) }
    }

    /// The version last played: by its id, else the one with its release when the version id drifted.
    static func find(_ itemId: String, in sources: [MediaSource]) -> MediaSource? {
        if let id = get(itemId), let same = sources.first(where: { $0.ownId == id }) { return same }
        guard let release = Preferences.stringDictionary(.playbackLastReleases)[itemId] else { return nil }
        return sources.first { $0.extra?.release == release }
    }

    private static func store(_ key: PrefKey, _ itemId: String, _ value: String) {
        var all = Preferences.stringDictionary(key)
        all[itemId] = value
        if all.count > limit, let evict = all.keys.first(where: { $0 != itemId }) {
            all.removeValue(forKey: evict)
        }
        Preferences.set(all, for: key)
    }
}
