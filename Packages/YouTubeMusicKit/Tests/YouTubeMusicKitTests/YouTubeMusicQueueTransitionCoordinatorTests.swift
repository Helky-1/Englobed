import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

private func transitionIntention(
    source: MusicSong,
    target: MusicSong,
    kind: YouTubeMusicQueueTransitionKind = .next
) -> YouTubeMusicQueueTransitionIntention {
    YouTubeMusicQueueTransitionIntention(
        kind: kind,
        sourceQueueEntryID: source.queueEntryID,
        target: target,
        historyLimit: 50
    )
}

@MainActor
private func performTransition(
    coordinator: YouTubeMusicQueueTransitionCoordinator,
    context: QueueTestContext,
    initial: YouTubeMusicQueueState,
    intention: YouTubeMusicQueueTransitionIntention,
    gate: QueueTestGate? = nil,
    loadGate: QueueTestGate? = nil,
    token: UInt64? = nil
) async -> YouTubeMusicQueueTransitionOutcome {
    await coordinator.performTransition(
        initial: initial,
        intention: intention,
        resolve: {
            if let gate {
                await gate.wait()
            }
            return true
        },
        isCurrent: {
            context.currentChecks += 1
            if let token {
                return context.isCurrent && context.token == token
            }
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
            context.transitions.append($0)
            return true
        }
    )
}

@Test
@MainActor
func nextSuspendedMoveRebasesOntoLatestQueue() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.c, fixture.d],
        history: [fixture.h],
        originalIDs: ["H", "A", "B", "C", "D"]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = transitionIntention(source: fixture.a, target: fixture.b)

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let moved = try #require(YouTubeMusicQueueEditor.moving("D", offset: -1, in: context.latest.snapshot))
    context.apply(moved)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(context.transitions.count == 1)
    #expect(commit.queue.current?.queueEntryID == "B")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["D", "C"])
    #expect(commit.queue.history.map(\.queueEntryID) == ["A", "H"])
    #expect(commit.latest.revision > initial.revision)
}

@Test
@MainActor
func nextSuspendedRemoveTargetNeverResurrectsIt() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.b),
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let removed = try #require(YouTubeMusicQueueEditor.removingUpNext("B", from: context.latest.snapshot))
    context.apply(removed)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .targetMissing)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot.upNext.map(\.queueEntryID) == ["C", "D"])
    #expect(!context.latest.snapshot.upNext.contains { $0.queueEntryID == "B" })
}

@Test
@MainActor
func nextSuspendedRemoveAfterTargetStaysRemoved() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.b),
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let removed = try #require(YouTubeMusicQueueEditor.removingUpNext("D", from: context.latest.snapshot))
    context.apply(removed)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(context.transitions.count == 1)
    #expect(commit.queue.current?.queueEntryID == "B")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["C"])
    #expect(!commit.queue.upNext.contains { $0.queueEntryID == "D" })
}

@Test
@MainActor
func previousSuspendedMutationPreservesLatestHistoryAndQueue() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.a],
        originalIDs: ["A", "B", "C", "D"]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.c, target: fixture.b, kind: .previous),
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let added = YouTubeMusicQueueEditor.adding(fixture.e, insertion: .append, to: context.latest.snapshot)
    let addedID = try #require(added.upNext.last?.queueEntryID)
    let removed = try #require(YouTubeMusicQueueEditor.removingHistory("A", from: added))
    context.apply(removed)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(commit.queue.current?.queueEntryID == "B")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["C", "D", addedID])
    #expect(commit.queue.history.isEmpty)
    #expect(commit.queue.originalQueueIDs == ["B", "C", "D", addedID])
}

@Test
@MainActor
func twoNextCommandsResolveInReverseOrderOnlyLatestCommits() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let firstGate = QueueTestGate()
    let secondGate = QueueTestGate()

    context.token = 1
    let first = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.b),
            gate: firstGate,
            token: 1
        )
    }
    await firstGate.waitUntilStarted()
    context.token = 2
    let second = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.c),
            gate: secondGate,
            token: 2
        )
    }
    await secondGate.waitUntilStarted()

    secondGate.open()
    let secondOutcome = await second.value
    firstGate.open()
    let firstOutcome = await first.value

    #expect(secondOutcome == .committed)
    #expect(firstOutcome == .cancelled)
    #expect(context.transitions.count == 1)
    #expect(context.transitions.first?.queue.current?.queueEntryID == "C")
}

@Test
@MainActor
func mutationBeforeCommitWithDelayedNotificationUsesCenterState() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let loadGate = QueueTestGate()

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.b),
            loadGate: loadGate
        )
    }
    await loadGate.waitUntilStarted()
    let moved = try #require(YouTubeMusicQueueEditor.moving("D", offset: -1, in: context.latest.snapshot))
    context.apply(moved)
    loadGate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(context.transitions.count == 1)
    #expect(commit.latest.revision > initial.revision)
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["D", "C"])
}

@Test
@MainActor
func pendingWriteIsAwaitedThenRebased() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    context.submitWrite()
    let moved = try #require(YouTubeMusicQueueEditor.moving("D", offset: -1, in: context.latest.snapshot))

    let outcome = await coordinator.performTransition(
        initial: initial,
        intention: transitionIntention(source: fixture.a, target: fixture.b),
        resolve: { true },
        isCurrent: {
            if context.loadCount == 1, context.latest.pendingWriteCount > 0 {
                context.completeWrite(moved)
            }
            return context.isCurrent
        },
        loadLatest: {
            context.loadCount += 1
            return context.latest
        },
        commit: {
            guard context.latest == $0.latest else { return false }
            context.transitions.append($0)
            return true
        }
    )

    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(context.loadCount == 2)
    #expect(context.latest.pendingWriteCount == 0)
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["D", "C"])
}

@Test
@MainActor
func writeSubmittedAfterLastReadRejectsCommitWithoutPublication() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()

    let outcome = await coordinator.performTransition(
        initial: initial,
        intention: transitionIntention(source: fixture.a, target: fixture.b),
        resolve: { true },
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
            context.transitions.append($0)
            return true
        }
    )

    #expect(outcome == .commitRejected)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.pendingWriteCount == 1)
}

@Test
@MainActor
func rebasePreservesOriginalIDsHistoryShuffleAndDuplicateVideoIDs() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.bDuplicate, fixture.c],
        history: [fixture.h],
        originalIDs: ["H", "A", "B", "B2", "C"]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.bDuplicate),
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let moved = try #require(YouTubeMusicQueueEditor.moving("B", offset: 1, in: context.latest.snapshot))
    context.apply(moved)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(commit.queue.current?.queueEntryID == "B2")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["B", "C"])
    #expect(commit.queue.history.map(\.queueEntryID) == ["A", "H"])
    #expect(commit.queue.originalQueueIDs == ["H", "A", "B", "B2", "C"])
    let occurrenceIDs = [commit.queue.current].compactMap { $0?.queueEntryID }
        + commit.queue.upNext.map(\.queueEntryID)
        + commit.queue.history.map(\.queueEntryID)
    #expect(Set(occurrenceIDs).count == occurrenceIDs.count)

    let restored = YouTubeMusicQueuePolicy.applyingShuffle(false, to: commit.queue)
    #expect(restored.current?.queueEntryID == "B2")
    #expect(restored.upNext.map(\.queueEntryID) == ["B", "C"])
    #expect(restored.history.map(\.queueEntryID) == ["A", "H"])
    #expect(restored.originalQueueIDs == nil)
    #expect(restored.current?.videoID == restored.upNext.first?.videoID)
    #expect(restored.current?.queueEntryID != restored.upNext.first?.queueEntryID)
}

@Test
@MainActor
func prefetchCandidatePolicySurvivesMoveAndTransitionRebases() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c, fixture.d])
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let candidateValid: @MainActor () -> Bool = {
        YouTubeMusicPrefetchPolicy.shouldPrefetch(
            isEnabled: true,
            isMusicPlayback: true,
            isPlayable: true,
            locationType: "File",
            candidateQueueEntryID: "B",
            currentQueueEntryID: "A"
        )
    }
    #expect(candidateValid())

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: transitionIntention(source: fixture.a, target: fixture.b),
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let moved = try #require(YouTubeMusicQueueEditor.moving("D", offset: -1, in: context.latest.snapshot))
    context.apply(moved)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(candidateValid())
    #expect(outcome == .committed)
    #expect(commit.queue.current?.queueEntryID == "B")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["D", "C"])
}

@Test
@MainActor
func settingsOnlyChangeDoesNotAdvanceQueueRevision() {
    let fixture = QueueTransitionFixture()
    let queue = fixture.state(current: fixture.a, upNext: [fixture.b]).snapshot
    var changedSettings = YouTubeLocalSnapshot(musicQueue: queue)
    changedSettings.settings.youtubeMusicRepeat = .all
    var revision = YouTubeMusicQueueRevision(7)

    let settingsOnlyChangeAccepted = revision.applyQueueChange(from: queue, to: changedSettings.musicQueue)
    #expect(settingsOnlyChangeAccepted)
    #expect(revision.value == 7)

    let moved = YouTubeMusicQueueEditor.moving("B", offset: 1, in: queue)
    #expect(moved == nil)
    let added = YouTubeMusicQueueEditor.adding(fixture.c, insertion: .append, to: queue)
    let queueChangeAccepted = revision.applyQueueChange(from: queue, to: added)
    #expect(queueChangeAccepted)
    #expect(revision.value == 8)
}

@Test
func queueRevisionOverflowFailsWithoutWrapping() {
    let fixture = QueueTransitionFixture()
    let queue = fixture.state(current: fixture.a, upNext: [fixture.b]).snapshot
    let added = YouTubeMusicQueueEditor.adding(fixture.c, insertion: .append, to: queue)
    var revision = YouTubeMusicQueueRevision(UInt64.max)

    let queueChangeAccepted = revision.applyQueueChange(from: queue, to: added)
    #expect(!queueChangeAccepted)
    #expect(revision.value == UInt64.max)
}

@Test
@MainActor
func recommendationIntentionKeepsExistingPolicy() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()

    let outcome = await performTransition(
        coordinator: coordinator,
        context: context,
        initial: initial,
        intention: transitionIntention(
            source: fixture.a,
            target: fixture.e,
            kind: .recommendation
        )
    )
    let commit = context.transitions.first
    #expect(outcome == .committed)
    #expect(commit?.queue.current?.queueEntryID == "E")
    #expect(commit?.queue.upNext.map(\.queueEntryID) == ["B", "C"])
    #expect(commit?.queue.history.map(\.queueEntryID) == ["A", "H"])
}

@Test
@MainActor
func recommendationTargetAddedDuringResolutionRejectsWithoutCommit() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = transitionIntention(
        source: fixture.a,
        target: fixture.e,
        kind: .recommendation
    )

    let task = Task { @MainActor in
        await performTransition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let added = YouTubeMusicQueueEditor.adding(
        fixture.e,
        insertion: .append,
        to: context.latest.snapshot
    )
    context.apply(added)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .incompatibleTarget)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot.upNext.map(\.queueEntryID) == ["B", "C", "E"])
}
