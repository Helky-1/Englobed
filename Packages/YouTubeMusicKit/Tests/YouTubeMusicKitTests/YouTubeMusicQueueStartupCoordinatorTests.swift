import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@MainActor
private final class StartupTestContext: @unchecked Sendable {
    var latest: YouTubeMusicQueueState
    var isCurrent = true
    var token: UInt64 = 1
    var currentChecks = 0
    var loadCount = 0
    var intentions: [YouTubeMusicQueueStartupIntention] = []
    var writes: [YouTubeMusicQueueSnapshot] = []
    var publications: [YouTubeMusicQueueStartupPublication] = []

    init(_ latest: YouTubeMusicQueueState) {
        self.latest = latest
    }

    func accepts(_ token: UInt64?) -> Bool {
        currentChecks += 1
        guard isCurrent else { return false }
        if let token { return self.token == token }
        return true
    }

    func apply(_ snapshot: YouTubeMusicQueueSnapshot) {
        guard snapshot != latest.snapshot else { return }
        var revision = latest.revision
        let updated = revision.applyQueueChange(from: latest.snapshot, to: snapshot)
        precondition(updated)
        latest = YouTubeMusicQueueState(
            snapshot: snapshot,
            revision: revision,
            pendingWriteCount: latest.pendingWriteCount
        )
    }
}

@MainActor
private func performStartup(
    coordinator: YouTubeMusicQueueStartupCoordinator,
    context: StartupTestContext,
    initial: YouTubeMusicQueueState,
    requested: YouTubeMusicQueueSnapshot,
    token: UInt64? = nil,
    loadGate: QueueTestGate? = nil,
    commitGate: QueueTestGate? = nil,
    beforeCommit: (@MainActor () -> Void)? = nil,
    afterPublish: (@MainActor () -> Void)? = nil,
    fixedResult: YouTubeMusicQueueStartupSaveResult? = nil,
    loadFails: Bool = false
) async -> YouTubeMusicQueueStartupOutcome {
    await coordinator.performStartup(
        initial: initial,
        requested: requested,
        historyLimit: 50,
        isCurrent: { context.accepts(token) },
        loadLatest: {
            context.loadCount += 1
            if let loadGate { await loadGate.wait() }
            if loadFails { return nil }
            return context.latest
        },
        commit: { intention in
            context.intentions.append(intention)
            if let commitGate { await commitGate.wait() }
            guard context.accepts(token) else { return .cancelled }
            if let beforeCommit { beforeCommit() }
            guard context.accepts(token) else { return .cancelled }
            if let fixedResult { return fixedResult }
            let decision = YouTubeMusicQueueStartupPolicy.decide(
                initial: intention.initial,
                requested: intention.requested,
                latest: context.latest.snapshot,
                historyLimit: intention.historyLimit,
                initialRevision: intention.initialRevision,
                latestRevision: context.latest.revision
            )
            switch decision {
            case let .reject(reason):
                return .rejected(reason)
            case let .commit(queue):
                context.apply(queue)
                context.writes.append(queue)
                let publication = YouTubeMusicQueueStartupPublication(
                    queue: queue,
                    revision: context.latest.revision
                )
                guard context.accepts(token) else { return .cancelled }
                context.publications.append(publication)
                if let afterPublish { afterPublish() }
                return .published(publication)
            }
        }
    )
}

@Test
@MainActor
func startupCommitsAndPublishesOneExactQueue() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let requested = YouTubeMusicQueueSnapshot(
        current: fixture.c,
        upNext: [fixture.d],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: requested
    )

    #expect(outcome == .committed(YouTubeMusicQueueStartupPublication(
        queue: requested,
        revision: context.latest.revision
    )))
    #expect(context.writes == [requested])
    #expect(context.publications.map(\.queue) == [requested])
}

@Test
@MainActor
func startupCancelledBeforeLoadHasNoCommit() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)
    context.isCurrent = false

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot
    )

    #expect(outcome == .cancelled)
    #expect(context.intentions.isEmpty)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupModelReplacementAfterLoadCancelsBeforeCommit() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        beforeCommit: { context.isCurrent = false },
        fixedResult: .published(YouTubeMusicQueueStartupPublication(
            queue: initial.snapshot,
            revision: initial.revision
        ))
    )

    #expect(outcome == .cancelled)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupStopDuringCommitGateCancelsPublication() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)
    let gate = QueueTestGate()
    let task = Task { @MainActor in
        await performStartup(
            coordinator: YouTubeMusicQueueStartupCoordinator(),
            context: context,
            initial: initial,
            requested: initial.snapshot,
            commitGate: gate
        )
    }
    await gate.waitUntilStarted()
    context.isCurrent = false
    gate.open()

    let outcome = await task.value
    #expect(outcome == .cancelled)
    #expect(context.writes.isEmpty)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupMutationDuringLoadIsIncludedBeforeCommit() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let latest = YouTubeMusicQueueSnapshot(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)
    let gate = QueueTestGate()
    let task = Task { @MainActor in
        await performStartup(
            coordinator: YouTubeMusicQueueStartupCoordinator(),
            context: context,
            initial: initial,
            requested: initial.snapshot,
            loadGate: gate
        )
    }
    await gate.waitUntilStarted()
    context.apply(latest)
    gate.open()

    let outcome = await task.value
    #expect(outcome == .committed(YouTubeMusicQueueStartupPublication(
        queue: latest,
        revision: context.latest.revision
    )))
    #expect(context.writes == [latest])
    #expect(context.publications.map(\.queue) == [latest])
}

@Test
@MainActor
func startupMutationAfterLastReadBeforeAtomicWriteIsNotOverwritten() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let latest = YouTubeMusicQueueSnapshot(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        beforeCommit: { context.apply(latest) }
    )

    #expect(outcome == .committed(YouTubeMusicQueueStartupPublication(
        queue: latest,
        revision: context.latest.revision
    )))
    #expect(context.latest.snapshot == latest)
    #expect(context.writes == [latest])
}

@Test
@MainActor
func startupDeletedTargetBeforeAtomicWriteRejectsWithoutPublication() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let latest = YouTubeMusicQueueSnapshot(
        current: fixture.b,
        upNext: [],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        beforeCommit: { context.apply(latest) }
    )

    #expect(outcome == .rejected(.targetMissing))
    #expect(context.writes.isEmpty)
    #expect(context.publications.isEmpty)
    #expect(context.latest.snapshot == latest)
}

@Test
@MainActor
func startupMovedTargetBeforeAtomicWriteRejectsWithoutPublication() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c])
    let latest = YouTubeMusicQueueSnapshot(
        current: fixture.b,
        upNext: [fixture.a, fixture.c],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        beforeCommit: { context.apply(latest) }
    )

    #expect(outcome == .rejected(.targetMissing))
    #expect(context.writes.isEmpty)
    #expect(context.publications.isEmpty)
    #expect(context.latest.snapshot == latest)
}

@Test
@MainActor
func startupAmbiguousRequestedAdditionDuringMutationIsRejected() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let requested = YouTubeMusicQueueSnapshot(
        current: fixture.a,
        upNext: [fixture.b, fixture.e],
        history: [],
        originalQueueIDs: nil
    )
    let latest = YouTubeMusicQueueSnapshot(
        current: fixture.a,
        upNext: [fixture.b, fixture.d],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: requested,
        beforeCommit: { context.apply(latest) }
    )

    #expect(outcome == .commitRejected)
    #expect(context.intentions.count == 4)
    #expect(context.writes.isEmpty)
    #expect(context.publications.isEmpty)
    #expect(context.latest.snapshot == latest)
}

@Test
@MainActor
func startupPersistenceFailureHasNoPublication() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        fixedResult: .persistenceFailed
    )

    #expect(outcome == .persistenceFailed)
    #expect(context.writes.isEmpty)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupPublicationFailureIsNotReportedAsCommitted() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        fixedResult: .publicationFailed
    )

    #expect(outcome == .publicationFailed)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupLoadFailureHasNoCommit() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        loadFails: true
    )

    #expect(outcome == .loadFailed)
    #expect(context.intentions.isEmpty)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupConcurrentMutationRetryIsBounded() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        fixedResult: .rejected(.concurrentMutation)
    )

    #expect(outcome == .commitRejected)
    #expect(context.intentions.count == 4)
    #expect(context.publications.isEmpty)
}

@Test
@MainActor
func startupABARevisionIsRejectedWithoutAnotherWrite() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let changed = YouTubeMusicQueueSnapshot(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)
    context.apply(changed)
    context.apply(initial.snapshot)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot
    )

    #expect(outcome == .commitRejected)
    #expect(context.intentions.count == 4)
    #expect(context.writes.isEmpty)
    #expect(context.publications.isEmpty)
    #expect(context.latest.snapshot == initial.snapshot)
    #expect(context.latest.revision > initial.revision)
}

@Test
@MainActor
func startupLaterMutationWinsAfterPublicationLinearization() async throws {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let later = YouTubeMusicQueueSnapshot(
        current: fixture.a,
        upNext: [fixture.b, fixture.c],
        history: [],
        originalQueueIDs: nil
    )
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        afterPublish: { context.apply(later) }
    )

    guard case let .committed(publication) = outcome else {
        Issue.record("Expected committed startup, got \(outcome)")
        return
    }
    #expect(publication.queue == initial.snapshot)
    #expect(context.latest.snapshot == later)
    #expect(context.publications.count == 1)
}

@Test
@MainActor
func startupPublicationRemainsCommittedWhenSourceIdentityChangesAfterPublish() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b])
    let context = StartupTestContext(initial)

    let outcome = await performStartup(
        coordinator: YouTubeMusicQueueStartupCoordinator(),
        context: context,
        initial: initial,
        requested: initial.snapshot,
        afterPublish: { context.isCurrent = false }
    )

    guard case .committed(_) = outcome else {
        Issue.record("Expected committed publication, got \(outcome)")
        return
    }
    #expect(context.publications.count == 1)
}

@Test
@MainActor
func startupTwoConcurrentTokensOnlyLatestPublishes() async {
    let fixture = QueueTransitionFixture()
    let initial = fixture.state(current: fixture.a, upNext: [fixture.b, fixture.c])
    let context = StartupTestContext(initial)
    let firstGate = QueueTestGate()
    let secondGate = QueueTestGate()
    context.token = 1
    let first = Task { @MainActor in
        await performStartup(
            coordinator: YouTubeMusicQueueStartupCoordinator(),
            context: context,
            initial: initial,
            requested: initial.snapshot,
            token: 1,
            commitGate: firstGate
        )
    }
    await firstGate.waitUntilStarted()
    context.token = 2
    let secondRequested = YouTubeMusicQueueSnapshot(
        current: fixture.c,
        upNext: [fixture.b],
        history: [],
        originalQueueIDs: nil
    )
    let second = Task { @MainActor in
        await performStartup(
            coordinator: YouTubeMusicQueueStartupCoordinator(),
            context: context,
            initial: initial,
            requested: secondRequested,
            token: 2,
            commitGate: secondGate
        )
    }
    await secondGate.waitUntilStarted()
    secondGate.open()
    let secondOutcome = await second.value
    firstGate.open()
    let firstOutcome = await first.value

    #expect(secondOutcome == .committed(YouTubeMusicQueueStartupPublication(
        queue: secondRequested,
        revision: context.latest.revision
    )))
    #expect(firstOutcome == .cancelled)
    #expect(context.publications.map(\.queue) == [secondRequested])
}

@Test func startupRejectedPhaseRestorationIsDeterministic() {
    #expect(YouTubeMusicQueueStartupPolicy.restoredPhase(
        previousPhase: .loading,
        modelExists: true
    ) == .loaded)
    #expect(YouTubeMusicQueueStartupPolicy.restoredPhase(
        previousPhase: .loading,
        modelExists: false
    ) == .idle)
    #expect(YouTubeMusicQueueStartupPolicy.restoredPhase(
        previousPhase: .failed,
        modelExists: true
    ) == .failed)
}
