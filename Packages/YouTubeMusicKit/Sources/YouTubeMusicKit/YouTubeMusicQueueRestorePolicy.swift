import Foundation
import YouTubeKit

public enum YouTubeMusicQueueRestorePolicy: Sendable {
    public static func transition(
        for queue: YouTubeMusicQueueSnapshot,
        nextID: YouTubeVideoID,
        historyLimit: Int
    ) -> YouTubeQueueTransition? {
        guard let current = queue.current else { return nil }
        return YouTubeQueuePolicy.transition(
            currentID: current.videoID.rawValue,
            queueIDs: queue.upNext.map { $0.videoID.rawValue },
            historyIDs: queue.history.map { $0.videoID.rawValue },
            nextID: nextID.rawValue,
            historyLimit: historyLimit
        )
    }
}
