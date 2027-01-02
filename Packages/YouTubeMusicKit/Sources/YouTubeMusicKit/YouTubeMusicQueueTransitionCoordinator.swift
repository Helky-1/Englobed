import Foundation
import YouTubeKit

public struct YouTubeMusicQueueRevision: Comparable, Sendable {
    public private(set) var value: UInt64

    public init(_ value: UInt64 = 0) {
        self.value = value
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.value < rhs.value
    }

    @discardableResult
    public mutating func applyQueueChange(
        from previous: YouTubeMusicQueueSnapshot,
        to next: YouTubeMusicQueueSnapshot
    ) -> Bool {
        guard previous != next else { return true }
        guard value < UInt64.max else { return false }
        value += 1
        return true
    }
}

public struct YouTubeMusicQueueState: Equatable, Sendable {
    public let snapshot: YouTubeMusicQueueSnapshot
    public let revision: YouTubeMusicQueueRevision
    public let pendingWriteCount: Int

    public init(
        snapshot: YouTubeMusicQueueSnapshot,
        revision: YouTubeMusicQueueRevision,
        pendingWriteCount: Int = 0
    ) {
        self.snapshot = snapshot
        self.revision = revision
        self.pendingWriteCount = pendingWriteCount
    }
}

public enum YouTubeMusicQueueTransitionKind: Equatable, Sendable {
    case next
    case previous
    case recommendation
}

public struct YouTubeMusicQueueTransitionIntention: Equatable, Sendable {
    public let kind: YouTubeMusicQueueTransitionKind
    public let sourceQueueEntryID: String
    public let target: MusicSong
    public let historyLimit: Int

    public var targetQueueEntryID: String {
        target.queueEntryID
    }

    public var requiresTargetExistence: Bool {
        kind != .recommendation
    }

    public init(
        kind: YouTubeMusicQueueTransitionKind,
        sourceQueueEntryID: String,
        target: MusicSong,
        historyLimit: Int
    ) {
        self.kind = kind
        self.sourceQueueEntryID = sourceQueueEntryID
        self.target = target
        self.historyLimit = historyLimit
    }
}

public struct YouTubeMusicQueueTransitionCommit: Equatable, Sendable {
    public let latest: YouTubeMusicQueueState
    public let transition: YouTubeQueueTransition
    public let queue: YouTubeMusicQueueSnapshot

    public init(
        latest: YouTubeMusicQueueState,
        transition: YouTubeQueueTransition,
        queue: YouTubeMusicQueueSnapshot
    ) {
        self.latest = latest
        self.transition = transition
        self.queue = queue
    }
}

public enum YouTubeMusicQueueTransitionOutcome: Equatable, Sendable {
    case committed
    case resolutionFailed
    case cancelled
    case targetMissing
    case incompatibleTarget
    case invalidQueue
    case commitRejected
}

public struct YouTubeMusicRadioReloadIntention: Equatable, Sendable {
    public let sourceQueueEntryID: String
    public let state: YouTubeMusicRadioState

    public init(sourceQueueEntryID: String, state: YouTubeMusicRadioState) {
        self.sourceQueueEntryID = sourceQueueEntryID
        self.state = state
    }
}

public struct YouTubeMusicRadioReloadCommit: Equatable, Sendable {
    public let latest: YouTubeMusicQueueState
    public let queue: YouTubeMusicQueueSnapshot
    public let radioState: YouTubeMusicRadioState

    public init(
        latest: YouTubeMusicQueueState,
        queue: YouTubeMusicQueueSnapshot,
        radioState: YouTubeMusicRadioState
    ) {
        self.latest = latest
        self.queue = queue
        self.radioState = radioState
    }
}

public enum YouTubeMusicRadioReloadOutcome: Equatable, Sendable {
    case committed
    case cancelled
    case commitRejected
}

public struct YouTubeMusicQueueTransitionCoordinator: Sendable {
    public init() {}

    @MainActor
    public func performTransition(
        initial: YouTubeMusicQueueState,
        intention: YouTubeMusicQueueTransitionIntention,
        resolve: @MainActor () async -> Bool,
        isCurrent: @MainActor () -> Bool,
        loadLatest: @MainActor () async -> YouTubeMusicQueueState?,
        commit: @MainActor (YouTubeMusicQueueTransitionCommit) -> Bool
    ) async -> YouTubeMusicQueueTransitionOutcome {
        guard await resolve() else { return .resolutionFailed }
        guard isCurrent() else { return .cancelled }
        var latest: YouTubeMusicQueueState?
        for _ in 0..<4 {
            latest = await loadLatest()
            guard let state = latest else { return .cancelled }
            if state.pendingWriteCount == 0 { break }
            guard isCurrent() else { return .cancelled }
        }
        guard let latest, latest.pendingWriteCount == 0,
              isCurrent(), latest.revision >= initial.revision else { return .cancelled }
        guard latest.snapshot.current?.queueEntryID == intention.sourceQueueEntryID else {
            return .cancelled
        }
        guard Self.hasUniqueOccurrenceIDs(latest.snapshot) else { return .invalidQueue }

        let queueIDs = latest.snapshot.upNext.map(\.queueEntryID)
        let historyIDs = latest.snapshot.history.map(\.queueEntryID)
        if intention.requiresTargetExistence,
           !queueIDs.contains(intention.targetQueueEntryID),
           !historyIDs.contains(intention.targetQueueEntryID) {
            return .targetMissing
        }
        switch intention.kind {
        case .next:
            guard queueIDs.contains(intention.targetQueueEntryID) else {
                return .incompatibleTarget
            }
        case .previous:
            guard historyIDs.first == intention.targetQueueEntryID else {
                return .incompatibleTarget
            }
        case .recommendation:
            guard latest.snapshot.current?.queueEntryID != intention.targetQueueEntryID,
                  !queueIDs.contains(intention.targetQueueEntryID)
            else { return .incompatibleTarget }
            guard !historyIDs.contains(intention.targetQueueEntryID)
            else { return .invalidQueue }
        }
        guard let transition = YouTubeQueuePolicy.transition(
            currentID: intention.sourceQueueEntryID,
            queueIDs: queueIDs,
            historyIDs: historyIDs,
            nextID: intention.targetQueueEntryID,
            historyLimit: intention.historyLimit
        ) else { return .targetMissing }

        var songsByID: [String: MusicSong] = [:]
        var latestSongs = latest.snapshot.upNext + latest.snapshot.history
        if let current = latest.snapshot.current {
            latestSongs.append(current)
        }
        for song in latestSongs {
            songsByID[song.queueEntryID] = song
        }
        let target = songsByID[intention.targetQueueEntryID] ?? intention.target
        songsByID[intention.targetQueueEntryID] = target
        let upNext = transition.queueIDs.compactMap { songsByID[$0] }
        let history = transition.historyIDs.compactMap { songsByID[$0] }
        guard upNext.count == transition.queueIDs.count,
              history.count == transition.historyIDs.count else { return .cancelled }
        let queue = YouTubeMusicQueuePolicy.reconcilingOriginalOrder(
            YouTubeMusicQueueSnapshot(
                current: target,
                upNext: upNext,
                history: history,
                originalQueueIDs: latest.snapshot.originalQueueIDs
            )
        )
        guard Self.hasUniqueOccurrenceIDs(queue) else { return .invalidQueue }
        let value = YouTubeMusicQueueTransitionCommit(
            latest: latest,
            transition: transition,
            queue: queue
        )
        return commit(value) ? .committed : .commitRejected
    }

    @MainActor
    public func performRadioReload(
        initial: YouTubeMusicQueueState,
        intention: YouTubeMusicRadioReloadIntention,
        resolve: @MainActor () async throws -> MusicWatchQueuePage,
        isCurrent: @MainActor () -> Bool,
        loadLatest: @MainActor () async -> YouTubeMusicQueueState?,
        commit: @MainActor (YouTubeMusicRadioReloadCommit) -> Bool
    ) async throws -> YouTubeMusicRadioReloadOutcome {
        let page = try await resolve()
        guard isCurrent() else { return .cancelled }
        var latest: YouTubeMusicQueueState?
        for _ in 0..<4 {
            latest = await loadLatest()
            guard let state = latest else { return .cancelled }
            if state.pendingWriteCount == 0 { break }
            guard isCurrent() else { return .cancelled }
        }
        guard let latest, latest.pendingWriteCount == 0,
              isCurrent(), latest.revision >= initial.revision,
              latest.snapshot.current?.queueEntryID == intention.sourceQueueEntryID,
              Self.hasUniqueOccurrenceIDs(latest.snapshot) else { return .cancelled }

        let merged = YouTubeMusicRadioPolicy.appending(
            page,
            to: intention.state,
            queue: latest.snapshot.upNext
        )
        let queue = YouTubeMusicQueuePolicy.reconcilingOriginalOrder(
            YouTubeMusicQueueSnapshot(
                current: latest.snapshot.current,
                upNext: merged.queue,
                history: latest.snapshot.history,
                originalQueueIDs: latest.snapshot.originalQueueIDs
            )
        )
        let value = YouTubeMusicRadioReloadCommit(
            latest: latest,
            queue: queue,
            radioState: merged.state
        )
        return commit(value) ? .committed : .commitRejected
    }

    private static func hasUniqueOccurrenceIDs(_ snapshot: YouTubeMusicQueueSnapshot) -> Bool {
        let ids = [snapshot.current].compactMap { $0?.queueEntryID }
            + snapshot.upNext.map(\.queueEntryID)
            + snapshot.history.map(\.queueEntryID)
        return Set(ids).count == ids.count
    }
}
