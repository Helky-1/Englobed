import Foundation
import YouTubeKit

public enum YouTubeLocalWatchLaterPolicy: Sendable {
    public static let limit = 500

    public static func validated(_ entries: [YouTubeLocalWatchLaterEntry]) -> [YouTubeLocalWatchLaterEntry] {
        var seen: Set<YouTubeVideoID> = []
        let unique = entries.compactMap { $0.validated() }.filter { entry in
            seen.insert(entry.videoID).inserted
        }
        return limitedPreservingOrder(unique)
    }

    public static func adding(
        metadata: YouTubeLocalVideoMetadata,
        at date: TimeInterval,
        to entries: [YouTubeLocalWatchLaterEntry]
    ) -> [YouTubeLocalWatchLaterEntry] {
        let current = validated(entries)
        guard date.isFinite, date >= 0,
              !current.contains(where: { $0.videoID == metadata.videoID }) else {
            return current
        }
        let candidate = YouTubeLocalWatchLaterEntry(
            metadata: metadata.validated(),
            addedAt: date
        )
        return validated(current + [candidate])
    }

    public static func removing(
        _ videoID: YouTubeVideoID,
        from entries: [YouTubeLocalWatchLaterEntry]
    ) -> [YouTubeLocalWatchLaterEntry] {
        validated(entries).filter { $0.videoID != videoID }
    }

    public static func merging(
        _ incoming: [YouTubeLocalWatchLaterEntry],
        into entries: [YouTubeLocalWatchLaterEntry]
    ) -> [YouTubeLocalWatchLaterEntry] {
        validated(entries + incoming)
    }

    public static func contains(
        _ videoID: YouTubeVideoID,
        in entries: [YouTubeLocalWatchLaterEntry]
    ) -> Bool {
        entries.contains { $0.videoID == videoID }
    }

    public static func focusID(
        afterRemoving videoID: YouTubeVideoID,
        from entries: [YouTubeLocalWatchLaterEntry]
    ) -> YouTubeVideoID? {
        let ids = entries.map(\.videoID)
        guard let index = ids.firstIndex(of: videoID) else { return ids.first }
        if index + 1 < ids.count { return ids[index + 1] }
        if index > 0 { return ids[index - 1] }
        return nil
    }

    private static func limitedPreservingOrder(
        _ entries: [YouTubeLocalWatchLaterEntry]
    ) -> [YouTubeLocalWatchLaterEntry] {
        guard entries.count > limit else { return entries }
        let retained = Set(entries.sorted { lhs, rhs in
            if lhs.addedAt == rhs.addedAt {
                return lhs.videoID.rawValue < rhs.videoID.rawValue
            }
            return lhs.addedAt > rhs.addedAt
        }.prefix(limit).map(\.videoID))
        return entries.filter { retained.contains($0.videoID) }
    }
}
