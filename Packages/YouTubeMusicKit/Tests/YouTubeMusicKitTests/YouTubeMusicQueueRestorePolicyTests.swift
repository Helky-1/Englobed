import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func restoredQueueSupportsNextAndPreviousWithoutPlaybackState() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current-1"),
        upNext: [
            makeLocalSong(2, queueEntryID: "next-2"),
            makeLocalSong(3, queueEntryID: "next-3"),
        ],
        history: [makeLocalSong(0, queueEntryID: "history-0")]
    )

    let forward = YouTubeMusicQueueRestorePolicy.transition(
        for: queue,
        nextQueueEntryID: "next-2",
        historyLimit: 50
    )
    #expect(forward == YouTubeQueueTransition(queueIDs: ["next-3"], historyIDs: ["current-1", "history-0"]))

    let restoredAfterForward = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(2, queueEntryID: "next-2"),
        upNext: [makeLocalSong(3, queueEntryID: "next-3")],
        history: [
            makeLocalSong(1, queueEntryID: "current-1"),
            makeLocalSong(0, queueEntryID: "history-0"),
        ]
    )
    let backward = YouTubeMusicQueueRestorePolicy.transition(
        for: restoredAfterForward,
        nextQueueEntryID: "current-1",
        historyLimit: 50
    )
    #expect(backward == YouTubeQueueTransition(
        queueIDs: ["next-2", "next-3"],
        historyIDs: ["history-0"]
    ))
}

@Test func restoredQueueAppliesReducedHistoryLimitAndNeverCreatesPlayback() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(2, queueEntryID: "current-2"),
        upNext: [makeLocalSong(3, queueEntryID: "next-3")],
        history: [
            makeLocalSong(1, queueEntryID: "history-1"),
            makeLocalSong(0, queueEntryID: "history-0"),
        ]
    )

    let transition = YouTubeMusicQueueRestorePolicy.transition(
        for: queue,
        nextQueueEntryID: "next-3",
        historyLimit: 1
    )

    #expect(transition?.historyIDs == ["current-2"])
    #expect(queue.current?.videoID == makeLocalID(2))
    #expect(YouTubeMusicQueueRestorePolicy.transition(
        for: .empty,
        nextQueueEntryID: "next-3",
        historyLimit: 50
    ) == nil)
}

@Test func restoredQueueKeepsDuplicateVideoOccurrencesDistinct() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [
            makeLocalSong(2, title: "First", queueEntryID: "first"),
            makeLocalSong(2, title: "Second", queueEntryID: "second"),
        ]
    )

    let transition = YouTubeMusicQueueRestorePolicy.transition(
        for: queue,
        nextQueueEntryID: "first",
        historyLimit: 50
    )

    #expect(transition?.queueIDs == ["second"])
    #expect(transition?.historyIDs == ["current"])
}
