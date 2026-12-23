import Foundation

public enum YouTubeMusicRepeatMode: String, Codable, CaseIterable, Sendable {
    case off
    case all
    case one
}

public enum YouTubeMusicRepeatAction: Equatable, Sendable {
    case next
    case replayCurrent
    case restartQueue
    case stop
}

public enum YouTubeMusicQueuePolicy: Sendable {
    public static func applyingShuffle(
        _ enabled: Bool,
        to queue: YouTubeMusicQueueSnapshot,
        random: (Int) -> Int = { upperBound in Int.random(in: 0..<upperBound) }
    ) -> YouTubeMusicQueueSnapshot {
        guard enabled else { return restoringOriginalOrder(queue) }
        var updated = queue
        if updated.originalQueueIDs == nil {
            updated.originalQueueIDs = playbackOrder(queue).map(\.queueEntryID)
        }
        guard queue.upNext.count > 1 else { return updated }
        var songs = queue.upNext
        for index in stride(from: songs.count - 1, through: 1, by: -1) {
            let other = max(0, min(index, random(index + 1)))
            songs.swapAt(index, other)
        }
        updated.upNext = songs
        return updated
    }

    public static func restoringOriginalOrder(
        _ queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot {
        guard let originalIDs = queue.originalQueueIDs else { return queue }
        var remaining = queue.upNext
        var restored: [MusicSong] = []
        var seen: Set<String> = []
        for id in originalIDs {
            guard !seen.contains(id),
                  let index = remaining.firstIndex(where: { $0.queueEntryID == id }) else {
                continue
            }
            seen.insert(id)
            restored.append(remaining.remove(at: index))
        }
        restored.append(contentsOf: remaining)
        var updated = queue
        updated.upNext = restored
        updated.originalQueueIDs = nil
        return updated
    }

    public static func reconcilingOriginalOrder(
        _ queue: YouTubeMusicQueueSnapshot
    ) -> YouTubeMusicQueueSnapshot {
        guard let originalIDs = queue.originalQueueIDs else { return queue }
        let orderedSongs = playbackOrder(queue)
        let activeIDs = Set(orderedSongs.map(\.queueEntryID))
        var seen: Set<String> = []
        var ids: [String] = []
        for id in originalIDs where activeIDs.contains(id) && !seen.contains(id) {
            seen.insert(id)
            ids.append(id)
        }
        for song in orderedSongs where !seen.contains(song.queueEntryID) {
            seen.insert(song.queueEntryID)
            ids.append(song.queueEntryID)
        }
        var updated = queue
        updated.originalQueueIDs = ids
        return updated
    }

    public static func nextRepeatMode(_ mode: YouTubeMusicRepeatMode) -> YouTubeMusicRepeatMode {
        let modes = YouTubeMusicRepeatMode.allCases
        guard let index = modes.firstIndex(of: mode) else { return .off }
        return modes[(index + 1) % modes.count]
    }

    public static func repeatAction(
        mode: YouTubeMusicRepeatMode,
        hasNext: Bool,
        hasHistory: Bool,
        autoplay: Bool
    ) -> YouTubeMusicRepeatAction {
        switch mode {
        case .one:
            return .replayCurrent
        case .all:
            if hasNext { return .next }
            return hasHistory ? .restartQueue : .replayCurrent
        case .off:
            return autoplay && hasNext ? .next : .stop
        }
    }

    private static func playbackOrder(_ queue: YouTubeMusicQueueSnapshot) -> [MusicSong] {
        Array(queue.history.reversed()) + (queue.current.map { [$0] } ?? []) + queue.upNext
    }
}

public enum YouTubeMusicSleepTimerPolicy: Sendable {
    public static let allowedMinutes = [15, 30, 45, 60, 90]

    public static func deadline(minutes: Int, now: Date) -> Date? {
        guard allowedMinutes.contains(minutes) else { return nil }
        return now.addingTimeInterval(TimeInterval(minutes * 60))
    }

    public static func remainingSeconds(deadline: Date?, now: Date) -> TimeInterval {
        guard let deadline else { return 0 }
        return max(0, deadline.timeIntervalSince(now))
    }
}
