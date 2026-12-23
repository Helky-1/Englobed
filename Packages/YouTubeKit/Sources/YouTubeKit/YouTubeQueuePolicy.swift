import Foundation

public struct YouTubeQueueTransition: Equatable, Sendable {
    public let queueIDs: [String]
    public let historyIDs: [String]

    public init(queueIDs: [String], historyIDs: [String]) {
        self.queueIDs = queueIDs
        self.historyIDs = historyIDs
    }
}

public enum YouTubeQueuePolicy: Sendable {
    public static let maximumHistoryCount = 50

    public static func transition(
        currentID: String,
        queueIDs: [String],
        historyIDs: [String],
        nextID: String,
        historyLimit: Int = YouTubeQueuePolicy.maximumHistoryCount
    ) -> YouTubeQueueTransition? {
        guard !currentID.isEmpty, !nextID.isEmpty, currentID != nextID else { return nil }
        if historyIDs.first == nextID {
            return YouTubeQueueTransition(
                queueIDs: [currentID] + queueIDs,
                historyIDs: Array(historyIDs.dropFirst().prefix(max(0, historyLimit)))
            )
        }
        let queue: [String]
        if let index = queueIDs.firstIndex(of: nextID) {
            queue = Array(queueIDs.dropFirst(index + 1))
        } else {
            queue = queueIDs
        }
        return YouTubeQueueTransition(
            queueIDs: queue,
            historyIDs: Array(([currentID] + historyIDs).prefix(max(0, historyLimit)))
        )
    }
}
