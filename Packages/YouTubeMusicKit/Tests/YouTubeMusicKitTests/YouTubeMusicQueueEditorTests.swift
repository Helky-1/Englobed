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

@Test func addingCreatesFreshOccurrencesAndPreservesDuplicateVideoIDs() {
    let source = makeLocalSong(1, title: "Source", queueEntryID: "source")
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(9, queueEntryID: "current"),
        upNext: [makeLocalSong(1, title: "Existing", queueEntryID: "existing")],
        history: [makeLocalSong(0, queueEntryID: "history")]
    )

    let playNext = YouTubeMusicQueueEditor.adding(source, insertion: .playNext, to: queue)
    #expect(playNext.current == queue.current)
    #expect(playNext.history == queue.history)
    #expect(playNext.upNext.count == 2)
    #expect(playNext.upNext[0].videoID == source.videoID)
    #expect(playNext.upNext[0].queueEntryID != "source")
    #expect(playNext.upNext[1].queueEntryID == "existing")

    let appended = YouTubeMusicQueueEditor.adding(source, insertion: .append, to: playNext)
    #expect(appended.upNext.count == 3)
    #expect(appended.upNext.map(\.videoID) == [source.videoID, source.videoID, source.videoID])
    #expect(Set(appended.upNext.map(\.queueEntryID)).count == 3)
    #expect(appended.upNext[1].queueEntryID == "existing")
    #expect(appended.upNext[2].queueEntryID != appended.upNext[0].queueEntryID)
}

@Test func addingReconcilesOriginalOrderWithoutDroppingExistingOccurrences() throws {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(9, queueEntryID: "current"),
        upNext: [makeLocalSong(1, queueEntryID: "existing")],
        originalQueueIDs: ["current", "existing"]
    )

    let updated = YouTubeMusicQueueEditor.adding(
        makeLocalSong(2, queueEntryID: "source"),
        insertion: .playNext,
        to: queue
    )
    let addedID = try #require(updated.upNext.first?.queueEntryID)

    #expect(addedID != "source")
    #expect(updated.originalQueueIDs == ["current", "existing", addedID])
    #expect(updated.upNext.map(\.queueEntryID) == [addedID, "existing"])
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

@Test func replayingCurrentPreservesDuplicateOccurrencesAndAppliesHistoryLimit() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, title: "Original", queueEntryID: "current"),
        upNext: [
            makeLocalSong(2, title: "First duplicate", queueEntryID: "duplicate-1"),
            makeLocalSong(2, title: "Second duplicate", queueEntryID: "duplicate-2"),
            makeLocalSong(3, queueEntryID: "next"),
        ],
        history: [
            makeLocalSong(1, queueEntryID: "history-current"),
            makeLocalSong(2, queueEntryID: "history-duplicate"),
            makeLocalSong(4, queueEntryID: "history-4"),
            makeLocalSong(5, queueEntryID: "history-5"),
        ]
    )

    let replayed = YouTubeMusicQueueEditor.replaying("current", historyLimit: 3, in: queue)

    #expect(replayed?.current?.queueEntryID == "current")
    #expect(replayed?.upNext.map(\.queueEntryID) == ["duplicate-1", "duplicate-2", "next"])
    #expect(replayed?.history.map(\.queueEntryID) == ["history-current", "history-duplicate", "history-4"])
    #expect(YouTubeMusicQueueEditor.replaying("missing", historyLimit: 3, in: queue) == nil)
}

@Test func replayingPreservesOriginalQueueIDsAcrossLocations() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [
            makeLocalSong(2, queueEntryID: "next-1"),
            makeLocalSong(3, queueEntryID: "next-2"),
        ],
        history: [makeLocalSong(0, queueEntryID: "history")],
        originalQueueIDs: ["history", "current", "next-1", "next-2"]
    )

    let fromUpNext = YouTubeMusicQueueEditor.replaying("next-1", historyLimit: 50, in: queue)
    #expect(fromUpNext?.originalQueueIDs == ["history", "current", "next-1", "next-2"])

    let fromHistory = YouTubeMusicQueueEditor.replaying("history", historyLimit: 50, in: queue)
    #expect(fromHistory?.originalQueueIDs == ["history", "current", "next-1", "next-2"])

    let fromCurrent = YouTubeMusicQueueEditor.replaying("current", historyLimit: 50, in: queue)
    #expect(fromCurrent?.originalQueueIDs == ["history", "current", "next-1", "next-2"])
}

@Test func duplicateVideoIDsAreEditedByQueueEntryIdentity() throws {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [
            makeLocalSong(2, title: "First", queueEntryID: "first"),
            makeLocalSong(2, title: "Second", queueEntryID: "second"),
            makeLocalSong(3, queueEntryID: "third"),
        ],
        history: [makeLocalSong(0, queueEntryID: "history")]
    )

    let removed = try #require(YouTubeMusicQueueEditor.removingUpNext("first", from: queue))
    #expect(removed.upNext.map(\.queueEntryID) == ["second", "third"])
    #expect(removed.upNext.first?.title == "Second")

    let replayed = try #require(YouTubeMusicQueueEditor.replaying("second", historyLimit: 50, in: removed))
    #expect(replayed.current?.queueEntryID == "second")
    #expect(replayed.upNext.map(\.queueEntryID) == ["third"])
    #expect(replayed.history.map(\.queueEntryID) == ["current", "history"])
    #expect(YouTubeMusicQueueEditor.focusID(afterRemovingUpNext: "second", in: queue) == "third")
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

@Test func addedOccurrencePersistsInSchemaNineAfterRelaunch() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "existing")]
    )
    let updated = YouTubeMusicQueueEditor.adding(
        makeLocalSong(2, queueEntryID: "source"),
        insertion: .append,
        to: queue
    )

    _ = try await repository.update { $0.musicQueue = updated }
    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()

    #expect(restored.schemaVersion == 9)
    #expect(restored.musicQueue == updated)
    #expect(restored.musicQueue.upNext.count == 2)
    #expect(Set(restored.musicQueue.upNext.map(\.queueEntryID)).count == 2)
}

@Test func editedQueuePersistsInSchemaNineAfterRelaunch() async throws {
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

    #expect(restored.schemaVersion == 9)
    #expect(restored.musicQueue == edited)
    #expect(restored.settings == initial.settings)
    #expect(storage.writeCount() == 3)
}
