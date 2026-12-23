import Foundation
import YouTubeMusicKit

enum MusicQueueFocus: Hashable, Sendable {
    case back
    case retry
    case clearQueue
    case clearHistory
    case replay(section: MusicQueueSection, videoID: String)
    case moveUp(videoID: String)
    case moveDown(videoID: String)
    case remove(section: MusicQueueSection, videoID: String)

    var rowID: String? {
        switch self {
        case .replay(let section, let videoID), .remove(let section, let videoID):
            return section.rowID(for: videoID)
        case .moveUp(let videoID), .moveDown(let videoID):
            return MusicQueueSection.upNext.rowID(for: videoID)
        case .back, .retry, .clearQueue, .clearHistory:
            return nil
        }
    }

    static func first(in queue: YouTubeMusicQueueSnapshot) -> MusicQueueFocus? {
        if let current = queue.current {
            return .replay(section: .current, videoID: current.videoID.rawValue)
        }
        if let upcoming = queue.upNext.first {
            return .replay(section: .upNext, videoID: upcoming.videoID.rawValue)
        }
        if let previous = queue.history.first {
            return .replay(section: .history, videoID: previous.videoID.rawValue)
        }
        return nil
    }
}
