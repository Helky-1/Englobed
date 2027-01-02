import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

private func f01Intention(
    source: MusicSong,
    target: MusicSong,
    kind: YouTubeMusicQueueTransitionKind
) -> YouTubeMusicQueueTransitionIntention {
    YouTubeMusicQueueTransitionIntention(
        kind: kind,
        sourceQueueEntryID: source.queueEntryID,
        target: target,
        historyLimit: 50
    )
}

@MainActor
private func performF01Transition(
    coordinator: YouTubeMusicQueueTransitionCoordinator,
    context: QueueTestContext,
    initial: YouTubeMusicQueueState,
    intention: YouTubeMusicQueueTransitionIntention,
    gate: QueueTestGate? = nil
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
            context.isCurrent
        },
        loadLatest: {
            context.latest
        },
        commit: {
            guard context.latest == $0.latest else { return false }
            context.transitions.append($0)
            return true
        }
    )
}

private func occurrenceIDs(_ queue: YouTubeMusicQueueSnapshot) -> [String] {
    [queue.current].compactMap { $0?.queueEntryID }
        + queue.upNext.map(\.queueEntryID)
        + queue.history.map(\.queueEntryID)
}

@Test
@MainActor
func previousSuspendedTargetMovedWithinHistoryRejects() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.a, fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.c, target: fixture.b, kind: .previous)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    context.apply(fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.a, fixture.b, fixture.h]
    ).snapshot)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .incompatibleTarget)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot.history.map(\.queueEntryID) == ["A", "B", "H"])
}

@Test
@MainActor
func previousSuspendedTargetMovedToUpNextRejects() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.a]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.c, target: fixture.b, kind: .previous)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    context.apply(fixture.state(
        current: fixture.c,
        upNext: [fixture.d, fixture.b],
        history: [fixture.a]
    ).snapshot)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .incompatibleTarget)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot.upNext.map(\.queueEntryID) == ["D", "B"])
}

@Test
@MainActor
func previousSuspendedTargetRemovedRejectsWithoutResurrection() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.a]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.c, target: fixture.b, kind: .previous)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let removed = try #require(YouTubeMusicQueueEditor.removingHistory("B", from: context.latest.snapshot))
    context.apply(removed)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .targetMissing)
    #expect(context.transitions.isEmpty)
    #expect(!occurrenceIDs(context.latest.snapshot).contains("B"))
}

@Test
@MainActor
func previousSuspendedImportedSnapshotWithReorderedHistoryRejects() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.a]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.c, target: fixture.b, kind: .previous)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    let importedQueue = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.a, fixture.b]
    ).snapshot
    let imported = try YouTubeLocalSnapshot(musicQueue: importedQueue).validated()
    #expect(imported.musicQueue == importedQueue)
    context.apply(imported.musicQueue)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .incompatibleTarget)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot.history.map(\.queueEntryID) == ["A", "B"])
}

@Test
@MainActor
func previousSuspendedOtherHistoryReorderKeepsPreviousIntent() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.a, fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.c, target: fixture.b, kind: .previous)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    context.apply(fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.b, fixture.h, fixture.a]
    ).snapshot)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(context.transitions.count == 1)
    #expect(commit.queue.current?.queueEntryID == "B")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["C", "D"])
    #expect(commit.queue.history.map(\.queueEntryID) == ["H", "A"])
    let ids = occurrenceIDs(commit.queue)
    #expect(Set(ids).count == ids.count)
}

@Test
@MainActor
func nextSuspendedTargetMovedWithinUpNextRebases() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.c, fixture.d],
        history: [fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.a, target: fixture.b, kind: .next)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    context.apply(fixture.state(
        current: fixture.a,
        upNext: [fixture.c, fixture.b, fixture.d],
        history: [fixture.h]
    ).snapshot)
    gate.open()

    let outcome = await task.value
    let commit = try #require(context.transitions.first)
    #expect(outcome == .committed)
    #expect(context.transitions.count == 1)
    #expect(commit.queue.current?.queueEntryID == "B")
    #expect(commit.queue.upNext.map(\.queueEntryID) == ["D"])
    #expect(commit.queue.history.map(\.queueEntryID) == ["A", "H"])
    let ids = occurrenceIDs(commit.queue)
    #expect(Set(ids).count == ids.count)
}

@Test
@MainActor
func nextSuspendedTargetMovedToHistoryRejects() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.a, target: fixture.b, kind: .next)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
            gate: gate
        )
    }
    await gate.waitUntilStarted()
    context.apply(fixture.state(
        current: fixture.a,
        upNext: [fixture.c],
        history: [fixture.b, fixture.h]
    ).snapshot)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .incompatibleTarget)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot.history.map(\.queueEntryID) == ["B", "H"])
}

@Test
@MainActor
func nextSuspendedSameVideoIDDoesNotReplaceDeletedTarget() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.bDuplicate, fixture.c]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()
    let gate = QueueTestGate()
    let intention = f01Intention(source: fixture.a, target: fixture.b, kind: .next)

    let task = Task { @MainActor in
        await performF01Transition(
            coordinator: coordinator,
            context: context,
            initial: initial,
            intention: intention,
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
    #expect(context.latest.snapshot.upNext.map(\.queueEntryID) == ["B2", "C"])
}

@Test
@MainActor
func duplicateInitialSnapshotRejectsWithoutRepair() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.a,
        upNext: [fixture.b, fixture.b],
        history: [fixture.h]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()

    let outcome = await performF01Transition(
        coordinator: coordinator,
        context: context,
        initial: initial,
        intention: f01Intention(source: fixture.a, target: fixture.b, kind: .next)
    )

    #expect(outcome == .invalidQueue)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot == initial.snapshot)
}

@Test
@MainActor
func incoherentFinalQueueRejectsWithoutCommit() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(
        current: fixture.c,
        upNext: [fixture.d],
        history: [fixture.a, fixture.b]
    )
    let context = QueueTestContext(initial)
    let coordinator = YouTubeMusicQueueTransitionCoordinator()

    let outcome = await performF01Transition(
        coordinator: coordinator,
        context: context,
        initial: initial,
        intention: f01Intention(source: fixture.c, target: fixture.b, kind: .recommendation)
    )

    #expect(outcome == .invalidQueue)
    #expect(context.transitions.isEmpty)
    #expect(context.latest.snapshot == initial.snapshot)
}
