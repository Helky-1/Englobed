import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

extension PlayerScreen {
    func legacyYouTubeCommandDecision(
        for next: Item,
        requestID: UUID?,
        hasKindPayload: Bool
    ) -> YouTubeMusicQueueLegacyCommandDecision {
        YouTubeMusicQueueCommandPolicy.decideLegacy(
            requestID: requestID,
            activeRequestID: model?.request.id,
            activeRequestIsYouTube: model?.request.isYouTubePlayback ?? false,
            activeRequestIsMusic: model?.request.isMusicPlayback ?? true,
            targetIsYouTube: next.isYouTubeVideo,
            targetIsMusic: next.isMusicTrack,
            hasKindPayload: hasKindPayload
        )
    }

    /// Titre YouTube non-Music suivant : résolution InnerTube puis démarrage dans ce player.
    func playOnYouTube(_ next: Item, from current: PlayerModel) async {
        defer { finding = nil }
        guard model === current, !current.stopped else { return }
        let sourceRequestID = current.request.id
        let initialDecision = legacyYouTubeCommandDecision(
            for: next,
            requestID: sourceRequestID,
            hasKindPayload: false
        )
        guard case .accept = initialDecision else { return }
        finding = next
        let transition = YouTubeQueuePolicy.transition(
            currentID: MusicItemBridge.queueIdentity(for: current.request.item),
            queueIDs: current.request.queue.map { MusicItemBridge.queueIdentity(for: $0) },
            historyIDs: current.request.youTubeQueueHistory.map { MusicItemBridge.queueIdentity(for: $0) },
            nextID: MusicItemBridge.queueIdentity(for: next),
            historyLimit: max(1, prefs.youtubeMusicMaxHistory)
        )
        guard let transition else { return }
        var itemsByID: [String: Item] = [:]
        for item in [current.request.item] + current.request.queue + current.request.youTubeQueueHistory {
            itemsByID[MusicItemBridge.queueIdentity(for: item)] = item
        }
        itemsByID[MusicItemBridge.queueIdentity(for: next)] = next
        let rest = transition.queueIDs.compactMap { itemsByID[$0] }
        let history = transition.historyIDs.compactMap { itemsByID[$0] }
        let resolved = await YouTubeItemBridge.makePlayRequest(for: next, startMs: nil, queue: rest)
        guard !Task.isCancelled, model === current, !current.stopped else { return }
        let latestDecision = legacyYouTubeCommandDecision(
            for: next,
            requestID: sourceRequestID,
            hasKindPayload: false
        )
        guard case .accept = latestDecision else { return }
        guard var request = resolved else {
            finish()
            return
        }
        request.youTubeQueueHistory = history
        request.rememberYouTubeRecent = current.request.rememberYouTubeRecent
        request.recordYouTubeHistory = current.request.recordYouTubeHistory
        current.stop()
        await start(request)
    }
}
