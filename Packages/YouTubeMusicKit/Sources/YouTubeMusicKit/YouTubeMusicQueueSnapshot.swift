import Foundation

public struct YouTubeMusicQueueSnapshot: Codable, Equatable, Sendable {
    public var current: MusicSong?
    public var upNext: [MusicSong]
    public var history: [MusicSong]

    public init(current: MusicSong? = nil, upNext: [MusicSong] = [], history: [MusicSong] = []) {
        self.current = current
        self.upNext = upNext
        self.history = history
    }

    public static var empty: YouTubeMusicQueueSnapshot {
        YouTubeMusicQueueSnapshot()
    }

    public var isEmpty: Bool {
        current == nil && upNext.isEmpty && history.isEmpty
    }
}
