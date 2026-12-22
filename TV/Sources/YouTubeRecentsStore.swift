import Foundation
import YouTubeKit

enum YouTubeRecentsStore {
    static let didChange = Notification.Name("youtube.recents.didChange")
    private static let recentsKey = "youtube.recentVideoIDs"

    static func loadIDs() -> [YouTubeVideoID] {
        YouTubeRecents.validatedIDs(
            from: UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
        )
    }

    static func remember(_ videoID: YouTubeVideoID) {
        let rawIDs = UserDefaults.standard.stringArray(forKey: recentsKey) ?? []
        let ids = YouTubeRecents.remembering(videoID, in: rawIDs)
        UserDefaults.standard.set(ids.map(\.rawValue), forKey: recentsKey)
        NotificationCenter.default.post(name: didChange, object: videoID.rawValue)
    }

    static func clearAll() {
        UserDefaults.standard.removeObject(forKey: recentsKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
