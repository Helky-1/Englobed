import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func movingUpNextPreservesIdentityAndOtherSections() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(2), makeLocalSong(3), makeLocalSong(4)],
        history: [makeLocalSong(0)]
    )

    let moved = YouTubeMusicQueueEditor.moving(makeLocalID(3), offset: -1, in: queue)

    #expect(moved?.upNext.map(\.videoID) == [makeLocalID(3), makeLocalID(2), makeLocalID(4)])
    #expect(moved?.current == queue.current)
    #expect(moved?.history == queue.history)
    #expect(YouTubeMusicQueueEditor.moving(makeLocalID(2), offset: -1, in: queue) == nil)
    #expect(YouTubeMusicQueueEditor.moving(makeLocalID(4), offset: 1, in: queue) == nil)
    #expect(YouTubeMusicQueueEditor.moving(makeLocalID(3), offset: 2, in: queue) == nil)
    #expect(queue.upNext.map(\.videoID) == [makeLocalID(2), makeLocalID(3), makeLocalID(4)])
}

@Test func removingIsScopedToTheSelectedSection() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(2), makeLocalSong(3)],
        history: [makeLocalSong(1), makeLocalSong(0)]
    )

    let withoutCurrent = YouTubeMusicQueueEditor.removingCurrent(from: queue)
    let withoutUpNext = YouTubeMusicQueueEditor.removingUpNext(makeLocalID(2), from: queue)
    let withoutHistory = YouTubeMusicQueueEditor.removingHistory(makeLocalID(1), from: queue)

    #expect(withoutCurrent?.current == nil)
    #expect(withoutCurrent?.upNext == queue.upNext)
    #expect(withoutCurrent?.history == queue.history)
    #expect(withoutUpNext?.upNext.map(\.videoID) == [makeLocalID(3)])
    #expect(withoutUpNext?.current == queue.current)
    #expect(withoutHistory?.history.map(\.videoID) == [makeLocalID(0)])
    #expect(withoutHistory?.current == queue.current)
    #expect(YouTubeMusicQueueEditor.removingUpNext(makeLocalID(9), from: queue) == nil)
}

@Test func clearingQueueAndHistoryAreIndependentExplicitOperations() throws {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(2)],
        history: [makeLocalSong(0)]
    )

    let clearedQueue = try #require(YouTubeMusicQueueEditor.clearingQueue(from: queue))
    let clearedHistory = try #require(YouTubeMusicQueueEditor.clearingHistory(from: queue))

    #expect(clearedQueue.current == nil)
    #expect(clearedQueue.upNext.isEmpty)
    #expect(clearedQueue.history == queue.history)
    #expect(clearedHistory.history.isEmpty)
    #expect(clearedHistory.current == queue.current)
    #expect(clearedHistory.upNext == queue.upNext)
    #expect(YouTubeMusicQueueEditor.clearingQueue(from: clearedQueue) == nil)
    #expect(YouTubeMusicQueueEditor.clearingHistory(from: clearedHistory) == nil)
}

@Test func replayingUpNextDropsSkippedTitlesAndRecordsPreviousCurrent() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(2), makeLocalSong(3), makeLocalSong(4)],
        history: [makeLocalSong(0)]
    )

    let replayed = YouTubeMusicQueueEditor.replaying(makeLocalID(3), historyLimit: 50, in: queue)

    #expect(replayed?.current?.videoID == makeLocalID(3))
    #expect(replayed?.upNext.map(\.videoID) == [makeLocalID(4)])
    #expect(replayed?.history.map(\.videoID) == [makeLocalID(1), makeLocalID(0)])
}

@Test func replayingHistoryRequeuesPreviousCurrentWithoutDuplicates() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(3),
        upNext: [makeLocalSong(4)],
        history: [makeLocalSong(2), makeLocalSong(1), makeLocalSong(0)]
    )

    let replayed = YouTubeMusicQueueEditor.replaying(makeLocalID(1), historyLimit: 50, in: queue)

    #expect(replayed?.current?.videoID == makeLocalID(1))
    #expect(replayed?.upNext.map(\.videoID) == [makeLocalID(3), makeLocalID(4)])
    #expect(replayed?.history.map(\.videoID) == [makeLocalID(2), makeLocalID(0)])
}

@Test func replayingCurrentDeduplicatesActiveQueueAndHistoryStably() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, title: "Original"),
        upNext: [makeLocalSong(2), makeLocalSong(2, title: "Duplicate"), makeLocalSong(3)],
        history: [makeLocalSong(1), makeLocalSong(2), makeLocalSong(4), makeLocalSong(5)]
    )

    let replayed = YouTubeMusicQueueEditor.replaying(makeLocalID(1), historyLimit: 2, in: queue)

    #expect(replayed?.current?.title == "Original")
    #expect(replayed?.upNext.map(\.videoID) == [makeLocalID(2), makeLocalID(3)])
    #expect(replayed?.upNext.first?.title == "Song 2")
    #expect(replayed?.history.map(\.videoID) == [makeLocalID(4), makeLocalID(5)])
    #expect(YouTubeMusicQueueEditor.replaying(makeLocalID(9), historyLimit: 2, in: queue) == nil)
}

@Test func focusFollowsTheNextRowThenThePreviousRow() {
    let queue = YouTubeMusicQueueSnapshot(
        upNext: [makeLocalSong(1), makeLocalSong(2), makeLocalSong(3)]
    )

    #expect(
        YouTubeMusicQueueEditor.focusID(afterRemovingUpNext: makeLocalID(1), in: queue)
            == makeLocalID(2)
    )
    #expect(
        YouTubeMusicQueueEditor.focusID(afterRemovingUpNext: makeLocalID(3), in: queue)
            == makeLocalID(2)
    )
    #expect(
        YouTubeMusicQueueEditor.focusID(
            afterRemovingUpNext: makeLocalID(2),
            in: YouTubeMusicQueueSnapshot(upNext: [makeLocalSong(2)])
        ) == nil
    )
}

@Test func editedQueuePersistsInSchemaThreeAfterRelaunch() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    let initial = try await repository.snapshot()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(2), makeLocalSong(3)],
        history: [makeLocalSong(0)]
    )
    _ = try await repository.update { $0.musicQueue = queue }
    let edited = try #require(YouTubeMusicQueueEditor.moving(makeLocalID(3), offset: -1, in: queue))

    _ = try await repository.update { $0.musicQueue = edited }
    let relaunched = YouTubeLocalDataRepository(storage: storage)
    let restored = try await relaunched.snapshot()

    #expect(restored.schemaVersion == 3)
    #expect(restored.musicQueue == edited)
    #expect(restored.settings == initial.settings)
    #expect(storage.writeCount() == 3)
}
