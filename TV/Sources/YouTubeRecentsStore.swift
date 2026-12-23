import Foundation
import YouTubeKit

enum YouTubeRecentsStore {
    static let didChange = Notification.Name("youtube.recents.didChange")
    private static let recentsKey = "youtube.recentVideoIDs"

    private static var limit: Int {
        let stored = Preferences.integer(.youtubeMaxRecents)
        return stored > 0 ? stored : YouTubeRecents.limit
    }

    static func loadIDs() -> [YouTubeVideoID] {
        YouTubeRecents.validatedIDs(
            from: UserDefaults.standard.stringArray(forKey: recentsKey) ?? [],
            limit: limit
        )
    }

    static func remember(_ videoID: YouTubeVideoID) {
        let rawIDs = UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
        let ids = YouTubeRecents.remembering(videoID, in: rawIDs, limit: limit)
        UserDefaults.standard.set(ids.map(\.rawValue), forKey: recentsKey)
        NotificationCenter.default.post(name: didChange, object: videoID.rawValue)
    }

    static func trimToLimit(_ limit: Int) {
        let rawIDs = UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
        let ids = YouTubeRecents.validatedIDs(from: rawIDs, limit: limit)
        let storedIDs = ids.map(\.rawValue)
        guard storedIDs != rawIDs else { return }
        UserDefaults.standard.set(storedIDs, forKey: recentsKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static func clearAll() {
        UserDefaults.standard.removeObject(forKey: recentsKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
