import Foundation

public struct YouTubeMusicQueueSnapshot: Codable, Equatable, Sendable {
    public var current: MusicSong?
    public var upNext: [MusicSong]
    public var history: [MusicSong]
    public var originalQueueIDs: [String]?

    public init(
        current: MusicSong? = nil,
        upNext: [MusicSong] = [],
        history: [MusicSong] = [],
        originalQueueIDs: [String]? = nil
    ) {
        self.current = current
        self.upNext = upNext
        self.history = history
        self.originalQueueIDs = originalQueueIDs
    }

    public static var empty: YouTubeMusicQueueSnapshot {
        YouTubeMusicQueueSnapshot()
    }

    public var isEmpty: Bool {
        current == nil && upNext.isEmpty && history.isEmpty
    }

    public static func == (lhs: YouTubeMusicQueueSnapshot, rhs: YouTubeMusicQueueSnapshot) -> Bool {
        func same(_ lhs: [MusicSong], _ rhs: [MusicSong]) -> Bool {
            lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { pair in
                pair.0.queueEntryID == pair.1.queueEntryID && pair.0 == pair.1
            }
        }
        func sameCurrent(_ lhs: MusicSong?, _ rhs: MusicSong?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (left?, right?): return left.queueEntryID == right.queueEntryID && left == right
            default: return false
            }
        }
        return sameCurrent(lhs.current, rhs.current) &&
            same(lhs.upNext, rhs.upNext) &&
            same(lhs.history, rhs.history) &&
            lhs.originalQueueIDs == rhs.originalQueueIDs
    }
}
