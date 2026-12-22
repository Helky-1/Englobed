import Foundation

public enum YouTubeRecents: Sendable {
    public static let limit = 8

    public static func validatedIDs(from rawIDs: [String]) -> [YouTubeVideoID] {
        var seen = Set<String>()
        let ids = rawIDs.compactMap { YouTubeVideoID($0) }.filter { id in
            seen.insert(id.rawValue).inserted
        }
        return Array(ids.prefix(limit))
    }

    public static func remembering(
        _ videoID: YouTubeVideoID,
        in rawIDs: [String]
    ) -> [YouTubeVideoID] {
        var ids = validatedIDs(from: rawIDs).filter { $0.rawValue != videoID.rawValue }
        ids.insert(videoID, at: 0)
        return Array(ids.prefix(limit))
    }
}
