import Foundation
import YouTubeKit

struct YouTubeSubscriptionFeedResult: Sendable {
    let index: Int
    let videos: [YouTubeUpNextItem]
    let failed: Bool
}
