import Foundation
import YouTubeKit

public enum YouTubeMusicHomePolicy: Sendable {
    public static func resumableHistory(
        _ entries: [YouTubeLocalHistoryEntry],
        limit: Int = 8
    ) -> [YouTubeLocalHistoryEntry] {
        Array(
            entries.filter { entry in
                guard entry.metadata.origin == .music, let progress = entry.progress else { return false }
                return YouTubeProgressPolicy.resumeMs(for: progress) != nil
            }
            .prefix(max(0, limit))
        )
    }

    public static func quickPicks(
        from shelves: [MusicShelf],
        limit: Int = 24
    ) -> [MusicSong] {
        var seen = Set<String>()
        return Array(
            shelves.flatMap(\.songs)
                .filter { seen.insert($0.videoID.rawValue).inserted }
                .prefix(max(0, limit))
        )
    }

    public static func collectionShelves(from shelves: [MusicShelf]) -> [MusicShelf] {
        shelves.compactMap { shelf in
            let collections = shelf.collections
            guard !collections.isEmpty else { return nil }
            return MusicShelf(
                title: shelf.title,
                strapline: shelf.strapline,
                items: collections.map { MusicShelfItem.collection($0) }
            )
        }
    }
}
