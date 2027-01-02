import Foundation

public enum YouTubeMusicQueueStartupRejection: Error, Equatable, Sendable {
    case invalidQueue
    case targetMissing
    case incompatibleTarget
    case concurrentMutation
}

public enum YouTubeMusicQueueStartupDecision: Equatable, Sendable {
    case commit(YouTubeMusicQueueSnapshot)
    case reject(YouTubeMusicQueueStartupRejection)
}

public enum YouTubeMusicQueueStartupRepositoryResult: Equatable, Sendable {
    case saved(YouTubeLocalSnapshot)
    case rejected(YouTubeMusicQueueStartupRejection)
}

public enum YouTubeMusicQueueStartupPolicy: Sendable {
    public static func selectInitialState(
        baseline: YouTubeMusicQueueState,
        baselineWriteGeneration: UInt64,
        baselineWasLoaded: Bool,
        loaded: YouTubeMusicQueueState,
        currentWriteGeneration: UInt64
    ) -> YouTubeMusicQueueState {
        guard !baselineWasLoaded,
              baseline.pendingWriteCount == 0,
              loaded.pendingWriteCount == 0,
              baselineWriteGeneration == currentWriteGeneration else {
            return baseline
        }
        return loaded
    }

    public static func restoredPhase(
        previousPhase: YouTubeMusicPlaybackPhase,
        modelExists: Bool
    ) -> YouTubeMusicPlaybackPhase {
        guard previousPhase == .loading else { return previousPhase }
        return modelExists ? .loaded : .idle
    }

    private enum Section: Equatable, Sendable {
        case current
        case upNext
        case history
    }

    private struct Occurrence: Equatable, Sendable {
        let song: MusicSong
        let section: Section
    }

    public static func decide(
        initial: YouTubeMusicQueueSnapshot,
        requested: YouTubeMusicQueueSnapshot,
        latest: YouTubeMusicQueueSnapshot,
        historyLimit: Int,
        initialRevision: YouTubeMusicQueueRevision,
        latestRevision: YouTubeMusicQueueRevision
    ) -> YouTubeMusicQueueStartupDecision {
        guard let requestedCurrent = requested.current else {
            return .reject(.targetMissing)
        }
        guard let initialOccurrences = occurrences(initial),
              let requestedOccurrences = occurrences(requested),
              let latestOccurrences = occurrences(latest) else {
            return .reject(.invalidQueue)
        }

        if latest == initial {
            if initialRevision != latestRevision {
                return .reject(.concurrentMutation)
            }
            let queue = normalized(requested, historyLimit: historyLimit)
            guard hasUniqueOccurrences(queue),
                  queue.current == requestedCurrent else {
                return .reject(.invalidQueue)
            }
            return .commit(queue)
        }

        var merged: [String: Occurrence] = [:]
        let IDs = Set(initialOccurrences.keys)
            .union(requestedOccurrences.keys)
            .union(latestOccurrences.keys)
        for id in IDs {
            let before = initialOccurrences[id]
            let intention = requestedOccurrences[id]
            let current = latestOccurrences[id]
            if before == nil, current == nil, intention != nil {
                return .reject(.concurrentMutation)
            }
            let selected: Occurrence?
            if intention == before {
                selected = current
            } else if current == before {
                selected = intention
            } else if intention == current {
                selected = intention
            } else {
                return .reject(.concurrentMutation)
            }
            if let selected {
                merged[id] = selected
            }
        }

        guard let current = merged[requestedCurrent.queueEntryID],
              current.section == .current,
              current.song == requestedCurrent else {
            return .reject(.targetMissing)
        }
        guard merged.values.filter({ $0.section == .current }).count == 1 else {
            return .reject(.incompatibleTarget)
        }

        let originalQueueIDs: [String]?
        if requested.originalQueueIDs == initial.originalQueueIDs {
            originalQueueIDs = latest.originalQueueIDs
        } else if latest.originalQueueIDs == initial.originalQueueIDs {
            originalQueueIDs = requested.originalQueueIDs
        } else if requested.originalQueueIDs == latest.originalQueueIDs {
            originalQueueIDs = requested.originalQueueIDs
        } else {
            return .reject(.concurrentMutation)
        }

        let upNext: [MusicSong]
        let history: [MusicSong]
        do {
            upNext = try mergedSongs(
                section: .upNext,
                initial: initial,
                requested: requested,
                latest: latest,
                merged: merged
            )
            history = try mergedSongs(
                section: .history,
                initial: initial,
                requested: requested,
                latest: latest,
                merged: merged
            )
        } catch {
            return .reject(.concurrentMutation)
        }

        let queue = normalized(
            YouTubeMusicQueueSnapshot(
                current: current.song,
                upNext: upNext,
                history: history,
                originalQueueIDs: originalQueueIDs
            ),
            historyLimit: historyLimit
        )
        guard hasUniqueOccurrences(queue), queue.current == requestedCurrent else {
            return .reject(.invalidQueue)
        }
        return .commit(queue)
    }

    private static func occurrences(
        _ queue: YouTubeMusicQueueSnapshot
    ) -> [String: Occurrence]? {
        var result: [String: Occurrence] = [:]
        func insert(_ song: MusicSong?, section: Section) -> Bool {
            guard let song else { return true }
            guard !song.queueEntryID.isEmpty else { return false }
            guard result[song.queueEntryID] == nil else { return false }
            result[song.queueEntryID] = Occurrence(song: song, section: section)
            return true
        }
        guard insert(queue.current, section: .current) else { return nil }
        for song in queue.upNext {
            guard insert(song, section: .upNext) else { return nil }
        }
        for song in queue.history {
            guard insert(song, section: .history) else { return nil }
        }
        return result
    }

    private static func mergedSongs(
        section: Section,
        initial: YouTubeMusicQueueSnapshot,
        requested: YouTubeMusicQueueSnapshot,
        latest: YouTubeMusicQueueSnapshot,
        merged: [String: Occurrence]
    ) throws -> [MusicSong] {
        let initialIDs = ids(section, in: initial)
        let requestedIDs = ids(section, in: requested)
        let latestIDs = ids(section, in: latest)
        let selected = Set(merged.values.filter { $0.section == section }.map { $0.song.queueEntryID })
        let orderedIDs: [String]
        if requestedIDs == initialIDs {
            orderedIDs = latestIDs
        } else if latestIDs == initialIDs {
            orderedIDs = requestedIDs
        } else if requestedIDs == latestIDs {
            orderedIDs = requestedIDs
        } else {
            throw YouTubeMusicQueueStartupRejection.concurrentMutation
        }
        let filtered = orderedIDs.filter { selected.contains($0) }
        guard Set(filtered) == selected, filtered.count == selected.count else {
            throw YouTubeMusicQueueStartupRejection.concurrentMutation
        }
        return try filtered.map { id in
            guard let song = merged[id]?.song else {
                throw YouTubeMusicQueueStartupRejection.concurrentMutation
            }
            return song
        }
    }

    private static func ids(
        _ section: Section,
        in queue: YouTubeMusicQueueSnapshot
    ) -> [String] {
        switch section {
        case .current:
            return queue.current.map { [$0.queueEntryID] } ?? []
        case .upNext:
            return queue.upNext.map(\.queueEntryID)
        case .history:
            return queue.history.map(\.queueEntryID)
        }
    }

    private static func normalized(
        _ queue: YouTubeMusicQueueSnapshot,
        historyLimit: Int
    ) -> YouTubeMusicQueueSnapshot {
        var queue = queue
        queue.history = Array(queue.history.prefix(max(1, historyLimit)))
        return YouTubeMusicQueuePolicy.reconcilingOriginalOrder(queue)
    }

    private static func hasUniqueOccurrences(_ queue: YouTubeMusicQueueSnapshot) -> Bool {
        occurrences(queue) != nil
    }
}
