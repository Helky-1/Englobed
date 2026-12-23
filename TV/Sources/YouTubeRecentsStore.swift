import Foundation
import YouTubeKit

@MainActor
enum YouTubeRecentsStore {
    static let didChange = YouTubeLocalDataCenter.didChange

    static func loadIDs() -> [YouTubeVideoID] {
        YouTubeLocalDataCenter.shared.recents
    }

    static func remember(_ videoID: YouTubeVideoID) {
        YouTubeLocalDataCenter.shared.update { snapshot in
            snapshot.remember(recent: videoID)
        }
    }

    static func clearAll() {
        YouTubeLocalDataCenter.shared.update { snapshot in
            snapshot.recents = []
        }
    }
}
