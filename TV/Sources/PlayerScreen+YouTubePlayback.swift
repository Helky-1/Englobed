import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

extension PlayerScreen {
    /// Titre suivant d'une file YouTube / YouTube Music : résolution InnerTube puis
    /// démarrage dans ce player, comme `playOnStremio` le fait pour les streams addon.
    func playOnYouTube(_ next: Item, from current: PlayerModel) async {
        finding = next
        defer { finding = nil }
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
        guard !Task.isCancelled else { return }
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
