import Foundation
import YouTubeKit

public enum YouTubeMusicQueueEditor: Sendable {
    public static func moving(
        _ queueEntryID: String,
        offset: Int,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard offset == -1 || offset == 1,
              let index = queue.upNext.firstIndex(where: { $0.queueEntryID == queueEntryID }) else {
            return nil
        }
        let destination = index + offset
        guard queue.upNext.indices.contains(destination) else { return nil }
        var updated = queue
        updated.upNext.swapAt(index, destination)
        return updated
    }

    public static func moving(
        _ videoID: YouTubeVideoID,
        offset: Int,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let song = queue.upNext.first(where: { $0.videoID == videoID }) else {
            return nil
        }
        return moving(song.queueEntryID, offset: offset, in: queue)
    }

    public static func adding(
        _ song: MusicSong,
        insertion: YouTubeQueueInsertion,
        to queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot {
        var occurrence = song
        occurrence.regenerateQueueEntryID()
        var updated = queue
        switch insertion {
        case .playNext:
            updated.upNext.insert(occurrence, at: 0)
        case .append:
            updated.upNext.append(occurrence)
        }
        return YouTubeMusicQueuePolicy.reconcilingOriginalOrder(updated)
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
        _ queueEntryID: String,
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let index = queue.upNext.firstIndex(where: { $0.queueEntryID == queueEntryID }) else {
            return nil
        }
        var updated = queue
        updated.upNext.remove(at: index)
        return updated
    }

    public static func removingUpNext(
        _ videoID: YouTubeVideoID,
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let song = queue.upNext.first(where: { $0.videoID == videoID }) else {
            return nil
        }
        return removingUpNext(song.queueEntryID, from: queue)
    }

    public static func removingHistory(
        _ queueEntryID: String,
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let index = queue.history.firstIndex(where: { $0.queueEntryID == queueEntryID }) else {
            return nil
        }
        var updated = queue
        updated.history.remove(at: index)
        return updated
    }

    public static func removingHistory(
        _ videoID: YouTubeVideoID,
        from queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let song = queue.history.first(where: { $0.videoID == videoID }) else {
            return nil
        }
        return removingHistory(song.queueEntryID, from: queue)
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
        _ queueEntryID: String,
        historyLimit: Int,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let location = location(of: queueEntryID, in: queue),
              let selected = song(queueEntryID, in: queue) else {
            return nil
        }
        var updated = queue
        switch location {
        case .current:
            break
        case .upNext(let index):
            updated.upNext = Array(queue.upNext.dropFirst(index + 1))
            updated.history = [queue.current].compactMap { $0 } + queue.history
        case .history(let index):
            updated.upNext = [queue.current].compactMap { $0 } + queue.upNext
            updated.history.remove(at: index)
        }
        updated.current = selected
        updated.history = Array(updated.history.prefix(max(0, historyLimit)))
        return updated
    }

    public static func replaying(
        _ videoID: YouTubeVideoID,
        historyLimit: Int,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot? {
        guard let matchedSong = song(videoID, in: queue) else {
            return nil
        }
        return replaying(matchedSong.queueEntryID, historyLimit: historyLimit, in: queue)
    }

    public static func focusID(
        afterRemovingUpNext queueEntryID: String,
        in queue: YouTubeMusicQueueSnapshot
    ) -> String? {
        guard let index = queue.upNext.firstIndex(where: { $0.queueEntryID == queueEntryID }) else {
            return nil
        }
        let remaining = queue.upNext.enumerated().compactMap { offset, song in
            offset == index ? nil : song
        }
        guard !remaining.isEmpty else { return nil }
        return remaining[min(index, remaining.count - 1)].queueEntryID
    }

    public static func focusID(
        afterRemovingUpNext videoID: YouTubeVideoID,
        in queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeVideoID? {
        guard let matchedSong = queue.upNext.first(where: { $0.videoID == videoID }),
              let focusID = focusID(afterRemovingUpNext: matchedSong.queueEntryID, in: queue),
              let focusedSong = self.song(focusID, in: queue) else {
            return nil
        }
        return focusedSong.videoID
    }

    public static func song(
        _ queueEntryID: String,
        in queue: YouTubeMusicQueueSnapshot
    ) -> MusicSong? {
        if let current = queue.current, current.queueEntryID == queueEntryID {
            return current
        }
        if let upcoming = queue.upNext.first(where: { $0.queueEntryID == queueEntryID }) {
            return upcoming
        }
        return queue.history.first(where: { $0.queueEntryID == queueEntryID })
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
        of queueEntryID: String,
        in queue: YouTubeMusicQueueSnapshot
    ) -> Location? {
        if queue.current?.queueEntryID == queueEntryID {
            return .current
        }
        if let index = queue.upNext.firstIndex(where: { $0.queueEntryID == queueEntryID }) {
            return .upNext(index)
        }
        if let index = queue.history.firstIndex(where: { $0.queueEntryID == queueEntryID }) {
            return .history(index)
        }
        return nil
    }

    private enum Location {
        case current
        case upNext(Int)
        case history(Int)
    }
}
