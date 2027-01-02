import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

private func startupQueue(
    _ current: MusicSong?,
    upNext: [MusicSong] = [],
    history: [MusicSong] = [],
    originalIDs: [String]? = nil
) -> YouTubeMusicQueueSnapshot {
    YouTubeMusicQueueSnapshot(
        current: current,
        upNext: upNext,
        history: history,
        originalQueueIDs: originalIDs
    )
}

private func committedQueue(
    _ decision: YouTubeMusicQueueStartupDecision
) -> YouTubeMusicQueueSnapshot? {
    guard case let .commit(queue) = decision else {
        Issue.record("Expected startup commit, got \(decision)")
        return nil
    }
    return queue
}

private func storedQueue(_ storage: MockLocalDataStorage) throws -> YouTubeMusicQueueSnapshot? {
    guard let data = storage.storedSnapshot() else { return nil }
    return try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data).musicQueue
}

private func decideStartup(
    initial: YouTubeMusicQueueSnapshot,
    requested: YouTubeMusicQueueSnapshot,
    latest: YouTubeMusicQueueSnapshot,
    historyLimit: Int,
    initialRevision: YouTubeMusicQueueRevision = YouTubeMusicQueueRevision(1),
    latestRevision: YouTubeMusicQueueRevision = YouTubeMusicQueueRevision(1)
) -> YouTubeMusicQueueStartupDecision {
    YouTubeMusicQueueStartupPolicy.decide(
        initial: initial,
        requested: requested,
        latest: latest,
        historyLimit: historyLimit,
        initialRevision: initialRevision,
        latestRevision: latestRevision
    )
}

private func makeStartupRepository(
    initial: YouTubeMusicQueueSnapshot
) async throws -> (MockLocalDataStorage, YouTubeLocalDataRepository) {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    _ = try await repository.update { $0.save(musicQueue: initial) }
    return (storage, repository)
}

@Test func startupWithoutMutationCommitsRequestedQueueAndTrimsHistory() throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let requested = startupQueue(fixture.a, upNext: [fixture.b], history: [fixture.h, fixture.e])

    let queue = try #require(committedQueue(decideStartup(
        initial: initial,
        requested: requested,
        latest: initial,
        historyLimit: 1
    )))

    #expect(queue.current == fixture.a)
    #expect(queue.upNext == [fixture.b])
    #expect(queue.history == [fixture.h])
}

@Test func startupRejectsMissingRequestedCurrent() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a)
    let decision = decideStartup(
        initial: initial,
        requested: startupQueue(nil),
        latest: initial,
        historyLimit: 50
    )
    #expect(decision == .reject(.targetMissing))
}

@Test func startupRejectsDuplicateRequestedOccurrenceIDs() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a)
    let requested = startupQueue(fixture.a, upNext: [fixture.b, fixture.b])
    let decision = decideStartup(
        initial: initial,
        requested: requested,
        latest: initial,
        historyLimit: 50
    )
    #expect(decision == .reject(.invalidQueue))
}

@Test func startupRejectsEmptyOccurrenceID() {
    let empty = makeLocalSong(1, queueEntryID: "")
    let initial = startupQueue(empty)
    let decision = decideStartup(
        initial: initial,
        requested: initial,
        latest: initial,
        historyLimit: 50
    )
    #expect(decision == .reject(.invalidQueue))
}

@Test func startupRejectsDuplicateLatestOccurrenceIDs() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a)
    let latest = startupQueue(fixture.a, upNext: [fixture.b, fixture.b])
    let decision = decideStartup(
        initial: initial,
        requested: initial,
        latest: latest,
        historyLimit: 50
    )
    #expect(decision == .reject(.invalidQueue))
}

@Test func startupDoesNotResurrectDeletedCurrentTarget() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b, fixture.c])
    let latest = startupQueue(fixture.b, upNext: [fixture.c])
    let decision = decideStartup(
        initial: initial,
        requested: initial,
        latest: latest,
        historyLimit: 50
    )
    #expect(decision == .reject(.targetMissing))
}

@Test func startupRejectsCurrentTargetMovedToUpNext() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b, fixture.c])
    let latest = startupQueue(fixture.b, upNext: [fixture.a, fixture.c])
    let decision = decideStartup(
        initial: initial,
        requested: initial,
        latest: latest,
        historyLimit: 50
    )
    #expect(decision == .reject(.targetMissing))
}

@Test func startupPreservesCompatibleLatestAddition() throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b, fixture.c])
    let latest = startupQueue(fixture.a, upNext: [fixture.b, fixture.c, fixture.d])

    let queue = try #require(committedQueue(decideStartup(
        initial: initial,
        requested: initial,
        latest: latest,
        historyLimit: 50
    )))

    #expect(queue == latest)
}

@Test func startupPreservesCompatibleLatestRemoval() throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let latest = startupQueue(fixture.a, upNext: [fixture.b, fixture.d])

    let queue = try #require(committedQueue(decideStartup(
        initial: initial,
        requested: initial,
        latest: latest,
        historyLimit: 50
    )))

    #expect(queue == latest)
    #expect(!queue.upNext.contains { $0.queueEntryID == fixture.c.queueEntryID })
}

@Test func startupPreservesCompatibleLatestReordering() throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let latest = startupQueue(fixture.a, upNext: [fixture.d, fixture.b, fixture.c])

    let queue = try #require(committedQueue(decideStartup(
        initial: initial,
        requested: initial,
        latest: latest,
        historyLimit: 50
    )))

    #expect(queue.upNext.map(\.queueEntryID) == ["D", "B", "C"])
}

@Test func startupRejectsAmbiguousRequestedOnlyAddition() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let requested = startupQueue(fixture.a, upNext: [fixture.b, fixture.e])
    let latest = startupQueue(fixture.a, upNext: [fixture.b, fixture.d])
    let decision = decideStartup(
        initial: initial,
        requested: requested,
        latest: latest,
        historyLimit: 50
    )
    #expect(decision == .reject(.concurrentMutation))
}

@Test func startupDistinguishesDuplicateVideoIDsByOccurrenceID() throws {
    let fixture = QueueTransitionFixture()
    let secondOccurrence = makeLocalSong(1, queueEntryID: "A-second")
    let initial = startupQueue(fixture.a)
    let requested = startupQueue(fixture.a, upNext: [secondOccurrence])

    let queue = try #require(committedQueue(decideStartup(
        initial: initial,
        requested: requested,
        latest: initial,
        historyLimit: 50
    )))

    #expect(queue.upNext.map(\.queueEntryID) == ["A-second"])
    #expect(queue.upNext.first?.videoID == queue.current?.videoID)
}

@Test func startupRejectsConflictingOriginalOrderMetadata() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b], originalIDs: ["A", "B"])
    let requested = startupQueue(fixture.a, upNext: [fixture.b], originalIDs: ["B", "A"])
    let latest = startupQueue(fixture.a, upNext: [fixture.b], originalIDs: ["A", "B", "C"])
    let decision = decideStartup(
        initial: initial,
        requested: requested,
        latest: latest,
        historyLimit: 50
    )
    #expect(decision == .reject(.concurrentMutation))
}

@Test func coldStartWithoutPendingWriteUsesLoadedBaseline() {
    let fixture = QueueTransitionFixture()
    let baseline = YouTubeMusicQueueState(
        snapshot: .empty,
        revision: YouTubeMusicQueueRevision(0)
    )
    let loaded = YouTubeMusicQueueState(
        snapshot: startupQueue(fixture.a),
        revision: YouTubeMusicQueueRevision(1)
    )
    let selected = YouTubeMusicQueueStartupPolicy.selectInitialState(
        baseline: baseline,
        baselineWriteGeneration: 4,
        baselineWasLoaded: false,
        loaded: loaded,
        currentWriteGeneration: 4
    )
    #expect(selected == loaded)
}

@Test func coldStartWriteDuringLoadKeepsOriginalBaseline() {
    let fixture = QueueTransitionFixture()
    let baseline = YouTubeMusicQueueState(
        snapshot: .empty,
        revision: YouTubeMusicQueueRevision(0)
    )
    let loaded = YouTubeMusicQueueState(
        snapshot: startupQueue(fixture.a),
        revision: YouTubeMusicQueueRevision(1)
    )
    let selected = YouTubeMusicQueueStartupPolicy.selectInitialState(
        baseline: baseline,
        baselineWriteGeneration: 4,
        baselineWasLoaded: false,
        loaded: loaded,
        currentWriteGeneration: 5
    )
    #expect(selected == baseline)
}

@Test func coldStartPendingWriteBeforeCaptureIsNotTreatedAsInitialLoad() {
    let fixture = QueueTransitionFixture()
    let baseline = YouTubeMusicQueueState(
        snapshot: .empty,
        revision: YouTubeMusicQueueRevision(0),
        pendingWriteCount: 1
    )
    let loaded = YouTubeMusicQueueState(
        snapshot: startupQueue(fixture.a),
        revision: YouTubeMusicQueueRevision(1)
    )
    let selected = YouTubeMusicQueueStartupPolicy.selectInitialState(
        baseline: baseline,
        baselineWriteGeneration: 4,
        baselineWasLoaded: false,
        loaded: loaded,
        currentWriteGeneration: 4
    )
    #expect(selected == baseline)
}

@Test func coldStartLoadedPendingWriteKeepsOriginalBaseline() {
    let fixture = QueueTransitionFixture()
    let baseline = YouTubeMusicQueueState(
        snapshot: .empty,
        revision: YouTubeMusicQueueRevision(0)
    )
    let loaded = YouTubeMusicQueueState(
        snapshot: startupQueue(fixture.a),
        revision: YouTubeMusicQueueRevision(1),
        pendingWriteCount: 1
    )
    let selected = YouTubeMusicQueueStartupPolicy.selectInitialState(
        baseline: baseline,
        baselineWriteGeneration: 4,
        baselineWasLoaded: false,
        loaded: loaded,
        currentWriteGeneration: 4
    )
    #expect(selected == baseline)
}

@Test func alreadyLoadedCenterKeepsCapturedBaseline() {
    let fixture = QueueTransitionFixture()
    let baseline = YouTubeMusicQueueState(
        snapshot: startupQueue(fixture.a),
        revision: YouTubeMusicQueueRevision(1)
    )
    let loaded = YouTubeMusicQueueState(
        snapshot: startupQueue(fixture.b),
        revision: YouTubeMusicQueueRevision(2)
    )
    let selected = YouTubeMusicQueueStartupPolicy.selectInitialState(
        baseline: baseline,
        baselineWriteGeneration: 4,
        baselineWasLoaded: true,
        loaded: loaded,
        currentWriteGeneration: 4
    )
    #expect(selected == baseline)
}

@Test func startupRejectsABAContentWithNewerRevision() {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let decision = decideStartup(
        initial: initial,
        requested: initial,
        latest: initial,
        historyLimit: 50,
        initialRevision: YouTubeMusicQueueRevision(1),
        latestRevision: YouTubeMusicQueueRevision(2)
    )
    #expect(decision == .reject(.concurrentMutation))
}

@Test func startupRepositoryPersistsTheExactAcceptedQueue() async throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let requested = startupQueue(fixture.c, upNext: [fixture.d, fixture.b])
    let (storage, repository) = try await makeStartupRepository(initial: initial)

    let result = try await repository.updateMusicQueueForStartup(
        initial: initial,
        initialRevision: YouTubeMusicQueueRevision(1),
        requested: requested,
        latestRevision: YouTubeMusicQueueRevision(1),
        historyLimit: 50
    )

    guard case let .saved(snapshot) = result else {
        Issue.record("Expected saved startup snapshot, got \(result)")
        return
    }
    #expect(snapshot.musicQueue == requested)
    #expect(try storedQueue(storage) == requested)
    #expect(try await repository.snapshot().musicQueue == requested)
}

@Test func startupRepositoryIncludesMutationSubmittedBeforeAtomicWrite() async throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let latest = startupQueue(fixture.a, upNext: [fixture.b, fixture.c])
    let (storage, repository) = try await makeStartupRepository(initial: initial)
    _ = try await repository.update { $0.save(musicQueue: latest) }

    let result = try await repository.updateMusicQueueForStartup(
        initial: initial,
        initialRevision: YouTubeMusicQueueRevision(1),
        requested: initial,
        latestRevision: YouTubeMusicQueueRevision(2),
        historyLimit: 50
    )

    guard case let .saved(snapshot) = result else {
        Issue.record("Expected compatible mutation to be saved, got \(result)")
        return
    }
    #expect(snapshot.musicQueue == latest)
    #expect(try storedQueue(storage) == latest)
}

@Test func startupRepositoryRejectionLeavesDeletedTargetDeleted() async throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let latest = startupQueue(fixture.b)
    let (storage, repository) = try await makeStartupRepository(initial: initial)
    _ = try await repository.update { $0.save(musicQueue: latest) }
    let before = storage.storedSnapshot()
    let beforeWriteCount = storage.writeCount()

    let result = try await repository.updateMusicQueueForStartup(
        initial: initial,
        initialRevision: YouTubeMusicQueueRevision(1),
        requested: initial,
        latestRevision: YouTubeMusicQueueRevision(2),
        historyLimit: 50
    )

    #expect(result == .rejected(.targetMissing))
    #expect(storage.storedSnapshot() == before)
    #expect(storage.writeCount() == beforeWriteCount)
    #expect(try storedQueue(storage) == latest)
}

@Test func startupRepositoryLaterMutationWinsAfterAcceptedStartup() async throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let later = startupQueue(fixture.a, upNext: [fixture.b, fixture.c])
    let (storage, repository) = try await makeStartupRepository(initial: initial)

    let result = try await repository.updateMusicQueueForStartup(
        initial: initial,
        initialRevision: YouTubeMusicQueueRevision(1),
        requested: initial,
        latestRevision: YouTubeMusicQueueRevision(1),
        historyLimit: 50
    )
    guard case .saved(_) = result else {
        Issue.record("Expected accepted startup, got \(result)")
        return
    }
    _ = try await repository.update { $0.save(musicQueue: later) }

    #expect(try storedQueue(storage) == later)
    #expect(try await repository.snapshot().musicQueue == later)
}

@Test func startupRepositoryWriteFailureDoesNotOverwriteLatestMutation() async throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let latest = startupQueue(fixture.a, upNext: [fixture.b, fixture.c])
    let (storage, repository) = try await makeStartupRepository(initial: initial)
    _ = try await repository.update { $0.save(musicQueue: latest) }
    let before = storage.storedSnapshot()
    storage.setWriteError(MockLocalDataFailure(message: "startup disk full"))

    do {
        _ = try await repository.updateMusicQueueForStartup(
            initial: initial,
            initialRevision: YouTubeMusicQueueRevision(1),
            requested: initial,
            latestRevision: YouTubeMusicQueueRevision(2),
            historyLimit: 50
        )
        Issue.record("Expected startup persistence to fail")
    } catch {
        #expect(error is MockLocalDataFailure)
    }

    #expect(storage.storedSnapshot() == before)
    #expect(try storedQueue(storage) == latest)
    #expect(try await repository.snapshot().musicQueue == latest)
}

@Test func startupRepositoryReadBackFailureRestoresPreviousSnapshot() async throws {
    let fixture = QueueTransitionFixture()
    let initial = startupQueue(fixture.a, upNext: [fixture.b])
    let (storage, repository) = try await makeStartupRepository(initial: initial)
    let before = storage.storedSnapshot()
    storage.setReadErrorAfterNextWrite(MockLocalDataFailure(message: "read back failed"))

    do {
        _ = try await repository.updateMusicQueueForStartup(
            initial: initial,
            initialRevision: YouTubeMusicQueueRevision(1),
            requested: startupQueue(fixture.c, upNext: [fixture.d]),
            latestRevision: YouTubeMusicQueueRevision(1),
            historyLimit: 50
        )
        Issue.record("Expected startup read-back to fail")
    } catch {
        #expect(error is MockLocalDataFailure)
    }

    #expect(storage.storedSnapshot() == before)
    #expect(try storedQueue(storage) == initial)
    #expect(try await repository.snapshot().musicQueue == initial)
}
