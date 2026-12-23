import Foundation
import YouTubeKit

extension YouTubeSearchFilter {
    var title: String {
        switch self {
        case .all: return L("All")
        case .videos: return L("Videos")
        case .channels: return L("Channels")
        case .playlists: return L("Playlists")
        }
    }
}
