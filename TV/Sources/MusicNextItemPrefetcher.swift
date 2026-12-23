import Foundation
import YouTubeMusicKit

@MainActor
final class MusicNextItemPrefetcher {
    private var task: Task<Void, Never>?
    private var request: PlayRequest?
    private var candidateQueueEntryID: String?
    private var activeRequestID: UUID?
    private var generation: UInt64 = 0

    func prefetch(
        item: Item?,
        activeRequestID: UUID,
        currentQueueEntryID: String?,
        isEnabled: Bool
    ) {
        guard let item,
              YouTubeMusicPrefetchPolicy.shouldPrefetch(
                  isEnabled: isEnabled,
                  isMusicPlayback: true,
                  isPlayable: item.playable,
                  locationType: item.locationType,
                  candidateQueueEntryID: MusicItemBridge.queueIdentity(for: item),
                  currentQueueEntryID: currentQueueEntryID
              ) else {
            cancel()
            return
        }

        let candidateID = MusicItemBridge.queueIdentity(for: item)
        guard candidateID != candidateQueueEntryID || activeRequestID != self.activeRequestID || (task == nil && request == nil) else {
            return
        }
        cancel()
        candidateQueueEntryID = candidateID
        self.activeRequestID = activeRequestID
        let generation = self.generation
        task = Task { @MainActor [weak self] in
            let resolved = await YouTubeItemBridge.makePlayRequest(for: item, startMs: nil, queue: [])
            guard let self, !Task.isCancelled,
                  self.generation == generation,
                  self.activeRequestID == activeRequestID,
                  self.candidateQueueEntryID == candidateID else { return }
            self.request = resolved
            self.task = nil
        }
    }

    func take(item: Item, activeRequestID: UUID) async -> PlayRequest? {
        let candidateID = MusicItemBridge.queueIdentity(for: item)
        guard candidateID == candidateQueueEntryID, activeRequestID == self.activeRequestID else {
            cancel()
            return nil
        }
        let pending = task
        let generation = self.generation
        let resolved: PlayRequest?
        if let request {
            resolved = request
        } else {
            await pending?.value
            resolved = self.request
        }
        guard self.generation == generation,
              candidateID == candidateQueueEntryID,
              activeRequestID == self.activeRequestID else { return nil }
        cancel()
        return resolved
    }

    func cancel() {
        generation &+= 1
        task?.cancel()
        task = nil
        request = nil
        candidateQueueEntryID = nil
        activeRequestID = nil
    }
}
