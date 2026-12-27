import Foundation

public struct YouTubeQueueTransition: Equatable, Sendable {
    public let queueIDs: [String]
    public let historyIDs: [String]

    public init(queueIDs: [String], historyIDs: [String]) {
        self.queueIDs = queueIDs
        self.historyIDs = historyIDs
    }
}

public enum YouTubeQueueInsertion: Sendable {
    case playNext
    case append
}

public enum YouTubeQueuePolicy: Sendable {
    public static let maximumHistoryCount = 50

    public static func adding(
        itemID: String,
        currentID: String,
        queueIDs: [String],
        historyIDs: [String],
        insertion: YouTubeQueueInsertion
    ) -> YouTubeQueueTransition? {
        guard !itemID.isEmpty, !currentID.isEmpty, itemID != currentID else { return nil }
        let remaining = queueIDs.filter { $0 != itemID }
        let queue: [String]
        switch insertion {
        case .playNext:
            queue = [itemID] + remaining
        case .append:
            queue = remaining + [itemID]
        }
        return YouTubeQueueTransition(queueIDs: queue, historyIDs: historyIDs)
    }

    public static func railIDs(
        currentID: String,
        queueIDs: [String],
        recommendationIDs: [String],
        limit: Int = 5
    ) -> [String] {
        guard !currentID.isEmpty, limit > 0 else { return [] }
        var seen: Set<String> = [currentID]
        var result: [String] = []
        for id in queueIDs + recommendationIDs {
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            result.append(id)
            if result.count == limit { break }
        }
        return result
    }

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
