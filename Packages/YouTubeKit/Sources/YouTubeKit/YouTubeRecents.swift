import Foundation

public enum YouTubeRecents: Sendable {
    public static let limit = 8

    public static func validatedIDs(
        from rawIDs: [String],
        limit: Int = YouTubeRecents.limit
    ) -> [YouTubeVideoID] {
        var seen = Set<String>()
        let ids = rawIDs.compactMap { YouTubeVideoID($0) }.filter { id in
            seen.insert(id.rawValue).inserted
        }
        return Array(ids.prefix(max(0, limit)))
    }

    public static func remembering(
        _ videoID: YouTubeVideoID,
        in rawIDs: [String],
        limit: Int = YouTubeRecents.limit
    ) -> [YouTubeVideoID] {
        var ids = validatedIDs(from: rawIDs, limit: limit).filter { $0.rawValue != videoID.rawValue }
        ids.insert(videoID, at: 0)
        return Array(ids.prefix(max(0, limit)))
    }
}
