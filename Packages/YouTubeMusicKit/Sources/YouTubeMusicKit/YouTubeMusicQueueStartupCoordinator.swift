import Foundation

public struct YouTubeMusicQueueStartupIntention: Equatable, Sendable {
    public let initial: YouTubeMusicQueueSnapshot
    public let initialRevision: YouTubeMusicQueueRevision
    public let requested: YouTubeMusicQueueSnapshot
    public let historyLimit: Int

    public init(
        initial: YouTubeMusicQueueSnapshot,
        initialRevision: YouTubeMusicQueueRevision,
        requested: YouTubeMusicQueueSnapshot,
        historyLimit: Int
    ) {
        self.initial = initial
        self.initialRevision = initialRevision
        self.requested = requested
        self.historyLimit = historyLimit
    }
}

public struct YouTubeMusicQueueStartupPublication: Equatable, Sendable {
    public let queue: YouTubeMusicQueueSnapshot
    public let revision: YouTubeMusicQueueRevision

    public init(queue: YouTubeMusicQueueSnapshot, revision: YouTubeMusicQueueRevision) {
        self.queue = queue
        self.revision = revision
    }
}

public typealias YouTubeMusicQueueStartupPublish = @MainActor (YouTubeMusicQueueStartupPublication) -> Bool

public enum YouTubeMusicQueueStartupSaveResult: Equatable, Sendable {
    case published(YouTubeMusicQueueStartupPublication)
    case rejected(YouTubeMusicQueueStartupRejection)
    case cancelled
    case loadFailed
    case persistenceFailed
    case publicationFailed
}

public enum YouTubeMusicQueueStartupOutcome: Equatable, Sendable {
    case committed(YouTubeMusicQueueStartupPublication)
    case cancelled
    case loadFailed
    case persistenceFailed
    case publicationFailed
    case rejected(YouTubeMusicQueueStartupRejection)
    case commitRejected
}

public struct YouTubeMusicQueueStartupCoordinator: Sendable {
    public init() {}

    @MainActor
    public func performStartup(
        initial: YouTubeMusicQueueState,
        requested: YouTubeMusicQueueSnapshot,
        historyLimit: Int,
        isCurrent: @MainActor () -> Bool,
        loadLatest: @MainActor () async -> YouTubeMusicQueueState?,
        commit: @MainActor (YouTubeMusicQueueStartupIntention) async -> YouTubeMusicQueueStartupSaveResult
    ) async -> YouTubeMusicQueueStartupOutcome {
        let intention = YouTubeMusicQueueStartupIntention(
            initial: initial.snapshot,
            initialRevision: initial.revision,
            requested: requested,
            historyLimit: historyLimit
        )

        for _ in 0..<4 {
            guard isCurrent() else { return .cancelled }
            var latest: YouTubeMusicQueueState?
            for _ in 0..<4 {
                latest = await loadLatest()
                guard isCurrent() else { return .cancelled }
                guard let state = latest else { return .loadFailed }
                if state.pendingWriteCount == 0 { break }
            }
            guard let latest, latest.pendingWriteCount == 0,
                  isCurrent(), latest.revision >= initial.revision else {
                return .commitRejected
            }

            let result = await commit(intention)
            if case let .published(publication) = result {
                return .committed(publication)
            }
            guard isCurrent() else { return .cancelled }
            switch result {
            case .published(_):
                return .commitRejected
            case .rejected(.concurrentMutation):
                continue
            case let .rejected(reason):
                return .rejected(reason)
            case .cancelled:
                return .cancelled
            case .loadFailed:
                return .loadFailed
            case .persistenceFailed:
                return .persistenceFailed
            case .publicationFailed:
                return .publicationFailed
            }
        }
        return .commitRejected
    }
}
