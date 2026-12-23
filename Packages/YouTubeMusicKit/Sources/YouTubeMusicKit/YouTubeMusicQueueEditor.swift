import Foundation
import YouTubeKit

public enum YouTubeMusicQueueEditor: Sendable {
    public static func moving(
        _ videoID: YouTubeVideoID,
        offset: Int,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard offset == -1 || offset == 1,
              let index = queue.upNext.firstIndex(where: { $0.videoID == videoID }) else {
            return nil
        }
        let destination = index + offset
        guard queue.upNext.indices.contains(destination) else { return nil }
        var updated = queue
        updated.upNext.swapAt(index, destination)
        return updated
    }

    public static func removingCurrent(
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard queue.current != nil else { return nil }
        var updated = queue
        updated.current = nil
        return updated
    }

    public static func removingUpNext(
        _ videoID: YouTubeVideoID,
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let index = queue.upNext.firstIndex(where: { $0.videoID == videoID }) else {
            return nil
        }
        var updated = queue
        updated.upNext.remove(at: index)
        return updated
    }

    public static func removingHistory(
        _ videoID: YouTubeVideoID,
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let index = queue.history.firstIndex(where: { $0.videoID == videoID }) else {
            return nil
        }
        var updated = queue
        updated.history.remove(at: index)
        return updated
    }

    public static func clearingQueue(
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard queue.current != nil || !queue.upNext.isEmpty else { return nil }
        var updated = queue
        updated.current = nil
        updated.upNext = []
        return updated
    }

    public static func clearingHistory(
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard !queue.history.isEmpty else { return nil }
        var updated = queue
        updated.history = []
        return updated
    }

    public static func replaying(
        _ videoID: YouTubeVideoID,
        historyLimit: Int,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let location = location(of: videoID, in: queue),
              let selected = song(videoID, in: queue) else {
            return nil
        }
        var updated = queue
        switch location {
        case .current:
            break
        case .upNext(let index):
            updated.upNext = Array(queue.upNext.dropFirst(index + 1))
            updated.history = [queue.current].compactMap { $0 } + queue.history
        case .history:
            updated.upNext = [queue.current].compactMap { $0 } + queue.upNext
            updated.history = queue.history.filter { $0.videoID != videoID }
        }
        updated.current = selected
        updated.upNext = unique(updated.upNext).filter { $0.videoID != videoID }
        let activeIDs = Set([videoID] + updated.upNext.map(\.videoID))
        updated.history = Array(
            unique(updated.history)
                .filter { !activeIDs.contains($0.videoID) }
                .prefix(max(0, historyLimit))
        )
        return updated
    }

    public static func focusID(
        afterRemovingUpNext videoID: YouTubeVideoID,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeVideoID? {
        guard let index = queue.upNext.firstIndex(where: { $0.videoID == videoID }) else {
            return nil
        }
        let remaining = queue.upNext.enumerated().compactMap { offset, song in
            offset == index ? nil : song
        }
        guard !remaining.isEmpty else { return nil }
        return remaining[min(index, remaining.count - 1)].videoID
    }

    public static func song(
        _ videoID: YouTubeVideoID,
        in queue: YouTubeMusicQueueSnapshot
    ) -> MusicSong? {
        if let current = queue.current, current.videoID == videoID {
            return current
        }
        if let upcoming = queue.upNext.first(where: { $0.videoID == videoID }) {
            return upcoming
        }
        return queue.history.first(where: { $0.videoID == videoID })
    }

    private static func location(
        of videoID: YouTubeVideoID,
        in queue: YouTubeMusicQueueSnapshot
    ) -> Location? {
        if queue.current?.videoID == videoID {
            return .current
        }
        if let index = queue.upNext.firstIndex(where: { $0.videoID == videoID }) {
            return .upNext(index)
        }
        if queue.history.contains(where: { $0.videoID == videoID }) {
            return .history
        }
        return nil
    }

    private static func unique(_ songs: [MusicSong]) -> [MusicSong] {
        var seen: Set<YouTubeVideoID> = []
        return songs.filter { seen.insert($0.videoID).inserted }
    }

    private enum Location {
        case current
        case upNext(Int)
        case history
    }
}
