import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@MainActor
private func performRadioReload(
    coordinator: YouTubeMusicQueueTransitionCoordinator,
    context: QueueTestContext,
    initial: YouTubeMusicQueueState,
    radioState: YouTubeMusicRadioState,
    page: MusicWatchQueuePage,
    gate: QueueTestGate? = nil,
    loadGate: QueueTestGate? = nil
) async throws -> YouTubeMusicRadioReloadOutcome {
    try await coordinator.performRadioReload(
        initial: initial,
        intention: YouTubeMusicRadioReloadIntention(
            sourceQueueEntryID: initial.snapshot.current?.queueEntryID ?? "",
            state: radioState
        ),
        resolve: {
            if let gate {
                await gate.wait()
            }
            return page
        },
        isCurrent: {
            context.currentChecks += 1
            return context.isCurrent
        },
        loadLatest: {
            if let loadGate {
                await loadGate.wait()
            }
            return context.latest
        },
        commit: {
            guard context.latest == $0.latest else { return false }
            context.radioReloads.append($0)
            return true
        }
    )
}

@Test
@MainActor
func radioSuspendedMoveRemoveMergesOntoLatestQueue() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [fixture.h],
        originalIDs: ["H", "A", "B", "C"]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let radioState = YouTubeMusicRadioState(
        seedVideoID: fixture.a.videoID,
        page: MusicWatchQueuePage(
            songs: [fixture.a, fixture.b],
            continuation: "token-1",
            seenTokens: []
        )
    )
    let page = MusicWatchQueuePage(
        songs: [fixture.d, fixture.c],
        continuation: "token-2",
        seenTokens: ["token-1"]
    )

    let task = Task { @MainActor in
        try await performRadioReload(
            coordinator: coordinator,
            context: context,
            initial: initial,
            radioState: radioState,
            page: page,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let moved = try #require(YouTubeMusicQueueEditor.moving("C", offset: -1, in: context.latest.snapshot))
    let removed = try #require(YouTubeMusicQueueEditor.removingUpNext("B", from: moved))
    context.apply(removed)
    gate.open()

    let outcome = try await task.value
    let commit = try #require(context.radioReloads.first)
    #expect(outcome == .committed)
    #expect(context.radioReloads.count == 1)
    #expect(commit.queue.current?.queueEntryID == "A")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["C", "D"])
    #expect(commit.queue.history.map(\.queueEntryID) == ["H"])
    #expect(commit.queue.originalQueueIDs == ["H", "A", "C", "D"])
    #expect(commit.radioState.continuation == "token-2")
    #expect(commit.radioState.seenTokens.contains("token-1"))
    #expect(commit.queue.upNext.filter { $0.queueEntryID == "C" }.count == 1)
    #expect(!commit.queue.upNext.contains { $0.queueEntryID == "B" })
}

@Test
@MainActor
func radioStopDuringResolutionCancelsWithoutPublication() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let radioState = YouTubeMusicRadioState(
        seedVideoID: fixture.a.videoID,
        page: MusicWatchQueuePage(songs: [fixture.a], continuation: "token-1", seenTokens: [])
    )
    let page = MusicWatchQueuePage(songs: [fixture.c], continuation: "token-2", seenTokens: ["token-1"])

    let task = Task { @MainActor in
        try await performRadioReload(
            coordinator: coordinator,
            context: context,
            initial: initial,
            radioState: radioState,
            page: page,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    context.isCurrent = false
    gate.open()

    let outcome = try await task.value
    #expect(outcome == .cancelled)
    #expect(context.radioReloads.isEmpty)
}

@Test
@MainActor
func radioReplacementDuringBarrierCancelsWithoutPublication() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let loadGate = QueueTestGate()
    let radioState = YouTubeMusicRadioState(
        seedVideoID: fixture.a.videoID,
        page: MusicWatchQueuePage(songs: [fixture.a], continuation: "token-1", seenTokens: [])
    )
    let page = MusicWatchQueuePage(songs: [fixture.c], continuation: "token-2", seenTokens: ["token-1"])

    let task = Task { @MainActor in
        try await performRadioReload(
            coordinator: coordinator,
            context: context,
            initial: initial,
            radioState: radioState,
            page: page,
            loadGate: loadGate
        )
    }
    await loadGate.waitUntilStarted()
    context.isCurrent = false
    loadGate.open()

    let outcome = try await task.value
    #expect(outcome == .cancelled)
    #expect(context.radioReloads.isEmpty)
}

@Test
@MainActor
func radioWriteSubmittedAfterLastReadRejectsCommit() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let radioState = YouTubeMusicRadioState(
        seedVideoID: fixture.a.videoID,
        page: MusicWatchQueuePage(songs: [fixture.a, fixture.b], continuation: "token-1", seenTokens: [])
    )
    let page = MusicWatchQueuePage(songs: [fixture.c], continuation: "token-2", seenTokens: ["token-1"])

    let outcome = try await coordinator.performRadioReload(
        initial: initial,
        intention: YouTubeMusicRadioReloadIntention(sourceQueueEntryID: "A", state: radioState),
        resolve: { page },
        isCurrent: {
            context.currentChecks += 1
            if context.currentChecks == 2 {
                context.submitWrite()
            }
            return context.isCurrent
        },
        loadLatest: { context.latest },
        commit: {
            guard context.latest == $0.latest else { return false }
            context.radioReloads.append($0)
            return true
        }
    )

    #expect(outcome == .commitRejected)
    #expect(context.radioReloads.isEmpty)
    #expect(context.latest.pendingWriteCount == 1)
}

@Test
@MainActor
func radioOwnSaveDoesNotAutoInvalidateAcceptedCommit() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b],
        originalIDs: ["A", "B"]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let radioState = YouTubeMusicRadioState(
        seedVideoID: fixture.a.videoID,
        page: MusicWatchQueuePage(songs: [fixture.a, fixture.b], continuation: "token-1", seenTokens: [])
    )
    let page = MusicWatchQueuePage(songs: [fixture.c], continuation: "token-2", seenTokens: ["token-1"])

    let outcome = try await coordinator.performRadioReload(
        initial: initial,
        intention: YouTubeMusicRadioReloadIntention(
            sourceQueueEntryID: "A",
            state: radioState
        ),
        resolve: { page },
        isCurrent: {
            context.currentChecks += 1
            return context.isCurrent
        },
        loadLatest: { context.latest },
        commit: {
            guard context.latest == $0.latest else { return false }
            context.radioReloads.append($0)
            context.apply($0.queue)
            return true
        }
    )

    #expect(outcome == .committed)
    #expect(context.radioReloads.count == 1)
    #expect(context.currentChecks == 2)
    #expect(context.latest.revision > initial.revision)
    #expect(context.latest.snapshot.upNext.map(\.queueEntryID) == ["B", "C"])
}
