import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func restoredQueueSupportsNextAndPreviousWithoutPlaybackState() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(2), makeLocalSong(3)],
        history: [makeLocalSong(0)]
    )

    let forward = YouTubeMusicQueueRestorePolicy.transition(for: queue, nextID: makeLocalID(2), historyLimit: 50)
    #expect(forward == YouTubeQueueTransition(queueIDs: [makeLocalID(3).rawValue], historyIDs: [makeLocalID(1).rawValue, makeLocalID(0).rawValue]))

    let restoredAfterForward = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(2),
        upNext: [makeLocalSong(3)],
        history: [makeLocalSong(1), makeLocalSong(0)]
    )
    let backward = YouTubeMusicQueueRestorePolicy.transition(for: restoredAfterForward, nextID: makeLocalID(1), historyLimit: 50)
    #expect(backward == YouTubeQueueTransition(
        queueIDs: [makeLocalID(2).rawValue, makeLocalID(3).rawValue],
        historyIDs: [makeLocalID(0).rawValue]
    ))
}

@Test func restoredQueueAppliesReducedHistoryLimitAndNeverCreatesPlayback() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(2),
        upNext: [makeLocalSong(3)],
        history: [makeLocalSong(1), makeLocalSong(0)]
    )

    let transition = YouTubeMusicQueueRestorePolicy.transition(for: queue, nextID: makeLocalID(3), historyLimit: 1)

    #expect(transition?.historyIDs == [makeLocalID(2).rawValue])
    #expect(queue.current?.videoID == makeLocalID(2))
    #expect(YouTubeMusicQueueRestorePolicy.transition(for: .empty, nextID: makeLocalID(3), historyLimit: 50) == nil)
}
