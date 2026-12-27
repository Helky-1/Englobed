import YouTubeKit
import YouTubeMusicKit

enum YouTubeContentFilterBridge {
    static func visible(
        _ items: [Item],
        filters: YouTubeLocalContentFilters
    ) -> [Item] {
        let current = YouTubeLocalContentFilterPolicy.validated(filters)
        return items.filter { item in
            guard let videoID = item.youtubeVideoID else { return true }
            return current.allows(
                videoID: videoID,
                channelID: item.channelId.flatMap(YouTubeChannelID.init),
                isShort: item.isShort
            )
        }
    }
}
