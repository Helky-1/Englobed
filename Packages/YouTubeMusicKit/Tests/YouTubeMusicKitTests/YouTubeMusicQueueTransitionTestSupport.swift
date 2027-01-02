import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@MainActor
final class QueueTestGate: @unchecked Sendable {
    private var opened = false
    private var started = false

    func wait(limit: Int = 20_000) async {
        started = true
        for _ in 0..<max(1, limit) {
            if opened { return }
            await Task.yield()
        }
        preconditionFailure("QueueTestGate.wait exceeded its bounded yield count")
    }

    func waitUntilStarted(limit: Int = 20_000) async {
        for _ in 0..<max(1, limit) {
            if started { return }
            await Task.yield()
        }
        preconditionFailure("QueueTestGate.waitUntilStarted exceeded its bounded yield count")
    }

    func open() {
        opened = true
    }
}

@MainActor
final class QueueTestContext: @unchecked Sendable {
    var latest: YouTubeMusicQueueState
    var isCurrent = true
    var token: UInt64 = 0
    var currentChecks = 0
    var loadCount = 0
    var transitions: [YouTubeMusicQueueTransitionCommit] = []
    var radioReloads: [YouTubeMusicRadioReloadCommit] = []

    init(_ latest: YouTubeMusicQueueState) {
        self.latest = latest
    }

    func apply(_ snapshot: YouTubeMusicQueueSnapshot) {
        var revision = latest.revision
        let revisionUpdated = revision.applyQueueChange(from: latest.snapshot, to: snapshot)
        precondition(revisionUpdated)
        latest = YouTubeMusicQueueState(
            snapshot: snapshot,
            revision: revision,
            pendingWriteCount: latest.pendingWriteCount
        )
    }

    func submitWrite() {
        latest = YouTubeMusicQueueState(
            snapshot: latest.snapshot,
            revision: latest.revision,
            pendingWriteCount: latest.pendingWriteCount + 1
        )
    }

    func completeWrite(_ snapshot: YouTubeMusicQueueSnapshot) {
        var revision = latest.revision
        let revisionUpdated = revision.applyQueueChange(from: latest.snapshot, to: snapshot)
        precondition(revisionUpdated)
        latest = YouTubeMusicQueueState(
            snapshot: snapshot,
            revision: revision,
            pendingWriteCount: max(0, latest.pendingWriteCount - 1)
        )
    }
}

struct QueueTransitionFixture: Sendable {
    let a = makeLocalSong(1, queueEntryID: "A")
    let b = makeLocalSong(2, queueEntryID: "B")
    let bDuplicate = makeLocalSong(2, queueEntryID: "B2")
    let c = makeLocalSong(3, queueEntryID: "C")
    let d = makeLocalSong(4, queueEntryID: "D")
    let e = makeLocalSong(5, queueEntryID: "E")
    let h = makeLocalSong(9, queueEntryID: "H")

    func state(
        current: MusicSong,
        upNext: [MusicSong],
        history: [MusicSong] = [],
        originalIDs: [String]? = nil,
        revision: UInt64 = 1
    ) -> YouTubeMusicQueueState {
        YouTubeMusicQueueState(
            snapshot: YouTubeMusicQueueSnapshot(
                current: current,
                upNext: upNext,
                history: history,
                originalQueueIDs: originalIDs
            ),
            revision: YouTubeMusicQueueRevision(revision)
        )
    }
}
