import Foundation
import YouTubeKit

public enum YouTubeMusicQueueRestorePolicy: Sendable {
    public static func transition(
        for queue: YouTubeMusicQueueSnapshot,
        nextQueueEntryID: String,
        historyLimit: Int
    ) -> YouTubeQueueTransition? {
        guard let current = queue.current else { return nil }
        return YouTubeQueuePolicy.transition(
            currentID: current.queueEntryID,
            queueIDs: queue.upNext.map(\.queueEntryID),
            historyIDs: queue.history.map(\.queueEntryID),
            nextID: nextQueueEntryID,
            historyLimit: historyLimit
        )
    }
}
