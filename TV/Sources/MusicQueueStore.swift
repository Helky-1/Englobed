import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class MusicQueueStore {
    typealias MutationCompletion = @MainActor (Bool, YouTubeMusicQueueSnapshot) -> Void

    enum Phase: Equatable {
        case loading
        case empty
        case failed
        case loaded(YouTubeMusicQueueSnapshot)
    }

    private let center: YouTubeLocalDataCenter
    private var mutationTask: Task<Void, Never>?
    private var mutationGeneration = YouTubeMusicQueueGeneration()
    private var lastMutation: (@Sendable (inout YouTubeLocalSnapshot) -> Void)?

    private(set) var actionFailed = false

    init(center: YouTubeLocalDataCenter = .shared) {
        self.center = center
    }

    var phase: Phase {
        if center.loadFailed {
            return .failed
        }
        guard center.isLoaded else { return .loading }
        return center.musicQueue.isEmpty ? .empty : .loaded(center.musicQueue)
    }

    var queue: YouTubeMusicQueueSnapshot {
        center.musicQueue
    }

    func load() async {
        actionFailed = false
        await center.load()
    }

    func move(
        _ queueEntryID: String,
        offset: Int,
        completion: @escaping MutationCompletion
    ) {
        mutate({ snapshot in
            if let updated = YouTubeMusicQueueEditor.moving(
                queueEntryID,
                offset: offset,
                in: snapshot.musicQueue
            ) {
                snapshot.musicQueue = updated
            }
        }, completion: completion)
    }

    func remove(
        _ queueEntryID: String,
        section: MusicQueueSection,
        completion: @escaping MutationCompletion
    ) {
        mutate({ snapshot in
            let updated: YouTubeMusicQueueSnapshot?
            switch section {
            case .current:
                updated = snapshot.musicQueue.current?.queueEntryID == queueEntryID
                    ? YouTubeMusicQueueEditor.removingCurrent(from: snapshot.musicQueue)
                    : nil
            case .upNext:
                updated = YouTubeMusicQueueEditor.removingUpNext(queueEntryID, from: snapshot.musicQueue)
            case .history:
                updated = YouTubeMusicQueueEditor.removingHistory(queueEntryID, from: snapshot.musicQueue)
            }
            if let updated {
                snapshot.musicQueue = updated
            }
        }, completion: completion)
    }

    func clearQueue(completion: @escaping MutationCompletion) {
        mutate({ snapshot in
            if let updated = YouTubeMusicQueueEditor.clearingQueue(from: snapshot.musicQueue) {
                snapshot.musicQueue = updated
            }
        }, completion: completion)
    }

    func clearHistory(completion: @escaping MutationCompletion) {
        mutate({ snapshot in
            if let updated = YouTubeMusicQueueEditor.clearingHistory(from: snapshot.musicQueue) {
                snapshot.musicQueue = updated
            }
        }, completion: completion)
    }

    func replay(for queueEntryID: String) -> YouTubeMusicQueueSnapshot? {
        YouTubeMusicQueueEditor.replaying(
            queueEntryID,
            historyLimit: center.settings.youtubeMusicMaxHistory,
            in: center.musicQueue
        )
    }

    func retryLastMutation(completion: @escaping MutationCompletion) {
        guard let lastMutation else {
            completion(false, queue)
            return
        }
        mutate(lastMutation, completion: completion)
    }

    func cancelMutations() {
        _ = mutationGeneration.next()
        mutationTask?.cancel()
        mutationTask = nil
    }

    private func mutate(
        _ transform: @escaping @Sendable (inout YouTubeLocalSnapshot) -> Void,
        completion: @escaping MutationCompletion
    ) {
        let generation = mutationGeneration.next()
        lastMutation = transform
        actionFailed = false
        mutationTask?.cancel()
        mutationTask = Task { [weak self] in
            guard let self else { return }
            await self.center.update(transform).value
            guard self.mutationGeneration.accepts(generation, isCancelled: Task.isCancelled) else {
                return
            }
            let succeeded = !self.center.lastOperationFailed
            self.actionFailed = !succeeded
            completion(succeeded, self.center.musicQueue)
        }
    }
}
