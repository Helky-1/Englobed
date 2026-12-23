import Foundation
import YouTubeMusicKit

enum MusicQueueFocus: Hashable, Sendable {
    case back
    case retry
    case clearQueue
    case clearHistory
    case replay(section: MusicQueueSection, queueEntryID: String)
    case moveUp(queueEntryID: String)
    case moveDown(queueEntryID: String)
    case remove(section: MusicQueueSection, queueEntryID: String)

    var rowID: String? {
        switch self {
        case .replay(let section, let queueEntryID), .remove(let section, let queueEntryID):
            return section.rowID(for: queueEntryID)
        case .moveUp(let queueEntryID), .moveDown(let queueEntryID):
            return MusicQueueSection.upNext.rowID(for: queueEntryID)
        case .back, .retry, .clearQueue, .clearHistory:
            return nil
        }
    }

    static func first(in queue: YouTubeMusicQueueSnapshot) -> MusicQueueFocus? {
        if let current = queue.current {
            return .replay(section: .current, queueEntryID: current.queueEntryID)
        }
        if let upcoming = queue.upNext.first {
            return .replay(section: .upNext, queueEntryID: upcoming.queueEntryID)
        }
        if let previous = queue.history.first {
            return .replay(section: .history, queueEntryID: previous.queueEntryID)
        }
        return nil
    }
}
