import Foundation
import YouTubeKit
import YouTubeMusicKit

extension PlayerModel {
    var visibleYouTubeUpNext: [Item] {
        YouTubeContentFilterBridge.visible(
            youTubeUpNext,
            filters: YouTubeLocalDataCenter.shared.contentFilters
        )
    }

    var youTubeUpNextRail: [Item] {
        let queue = request.queue.filter { $0.playable && $0.locationType != "Virtual" }
        let recommendations = visibleYouTubeUpNext.filter { $0.playable && $0.locationType != "Virtual" }
        let items = queue + recommendations
        let ids = YouTubeQueuePolicy.railIDs(
            currentID: request.item.id,
            queueIDs: queue.map(\.id),
            recommendationIDs: recommendations.map(\.id)
        )
        return ids.compactMap { id in
            items.first { $0.id == id }
        }
    }

    @discardableResult
    func enqueueYouTube(_ item: Item, insertion: YouTubeQueueInsertion) -> Bool {
        guard usesYouTubeUpNext, !isLive, item.isYouTubeVideo,
              item.playable, item.locationType != "Virtual" else { return false }
        guard let transition = YouTubeQueuePolicy.adding(
            itemID: item.id,
            currentID: request.item.id,
            queueIDs: request.queue.map(\.id),
            historyIDs: request.youTubeQueueHistory.map(\.id),
            insertion: insertion
        ) else { return false }
        var itemsByID: [String: Item] = [:]
        for queued in request.queue + request.youTubeQueueHistory {
            itemsByID[queued.id] = queued
        }
        itemsByID[item.id] = item
        request.queue = transition.queueIDs.compactMap { itemsByID[$0] }
        nextEpisode = request.queue.first { $0.playable && $0.locationType != "Virtual" }
        return nextEpisode != nil
    }

    func youTubeQueueNotice(for insertion: YouTubeQueueInsertion) -> String {
        switch insertion {
        case .playNext:
            return L("Will play next")
        case .append:
            return L("Added to queue")
        }
    }
}
