import Foundation

public enum YouTubeRelatedHistoryPolicy: Sendable {
    public static let limit = 12

    public static func sourceID(in historyIDs: [YouTubeVideoID]) -> YouTubeVideoID? {
        historyIDs.first
    }

    public static func items(
        from items: [YouTubeUpNextItem],
        excluding sourceID: YouTubeVideoID?,
        limit: Int = YouTubeRelatedHistoryPolicy.limit
    ) -> [YouTubeUpNextItem] {
        guard limit > 0 else { return [] }
        var seen: Set<YouTubeVideoID> = []
        return Array(items.filter { item in
            guard item.videoID != sourceID else { return false }
            return seen.insert(item.videoID).inserted
        }.prefix(limit))
    }
}
