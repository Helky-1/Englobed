import Combine
import Foundation
import Testing
@testable import EnglobeDCore

private typealias TestGate = PlaybackSessionEventGate<UUID, UInt64>
private typealias TestContext = PlaybackSessionEventContext<UUID, UInt64>

private final class ContextBox: @unchecked Sendable {
    var value: TestContext

    init(_ value: TestContext) {
        self.value = value
    }
}

private final class PlaybackRecorder: @unchecked Sendable {
    var values: [String] = []
    var cancellables: [AnyCancellable] = []
}

private func makeContext(
    generation: UInt64,
    requestID: UUID,
    owner: UInt64?,
    committedGeneration: UInt64 = 0,
    stopped: Bool = false,
    ownerIsValid: Bool = true
) -> TestContext {
    TestContext(
        generation: generation,
        requestID: requestID,
        owner: owner,
        committedGeneration: committedGeneration,
        stopped: stopped,
        ownerIsValid: ownerIsValid
    )
}

@Test func resetDuringEngineLoadRejectsCommitAndAllowsSafeCleanup() {
    let requestID = UUID()
    let gate = TestGate(generation: 1, requestID: requestID, owner: 1, requiresCommit: false)
    let running = makeContext(generation: 1, requestID: requestID, owner: 1)
    #expect(gate.accepts(running))

    let reset = makeContext(
        generation: 1,
        requestID: requestID,
        owner: 1,
        ownerIsValid: false
    )
    #expect(!gate.accepts(reset))
    let recorder = PlaybackRecorder()
    if allowsPlaybackStaleLoadEngineCleanup(
        gate: gate,
        context: reset,
        cancelled: false,
        hasActiveReplacementLease: false
    ) {
        recorder.values.append("stop")
    }
    #expect(recorder.values == ["stop"])
}

@Test func providerChangeDuringEngineLoadProtectsReplacementLease() {
    let requestID = UUID()
    let gate = TestGate(generation: 1, requestID: requestID, owner: 1, requiresCommit: false)
    let replacement = makeContext(
        generation: 1,
        requestID: requestID,
        owner: 1,
        ownerIsValid: false
    )
    #expect(!gate.accepts(replacement))
    #expect(!allowsPlaybackStaleLoadEngineCleanup(
        gate: gate,
        context: replacement,
        cancelled: false,
        hasActiveReplacementLease: true
    ))
}

@Test func oldOwnerCannotStopRecentEngine() {
    let firstRequest = UUID()
    let secondRequest = UUID()
    let oldGate = TestGate(generation: 1, requestID: firstRequest, owner: 1, requiresCommit: false)
    let recent = makeContext(
        generation: 2,
        requestID: secondRequest,
        owner: 2,
        committedGeneration: 2
    )
    #expect(!oldGate.accepts(recent))
    #expect(!allowsPlaybackStaleLoadEngineCleanup(
        gate: oldGate,
        context: recent,
        cancelled: false,
        hasActiveReplacementLease: true
    ))
}

@Test func nonIPTVLoadAndCommitKeepNominalBehavior() {
    let requestID = UUID()
    let loadGate = TestGate(generation: 1, requestID: requestID, owner: nil, requiresCommit: false)
    let loading = makeContext(generation: 1, requestID: requestID, owner: nil)
    #expect(loadGate.accepts(loading))

    let stateGate = TestGate(generation: 1, requestID: requestID, owner: nil, requiresCommit: true)
    #expect(!stateGate.accepts(loading))
    let committed = makeContext(
        generation: 1,
        requestID: requestID,
        owner: nil,
        committedGeneration: 1
    )
    #expect(stateGate.accepts(committed))
}

@Test func cancelledLoadCannotCommit() {
    let requestID = UUID()
    let gate = TestGate(generation: 1, requestID: requestID, owner: 1, requiresCommit: false)
    let context = makeContext(generation: 1, requestID: requestID, owner: 1)
    #expect(!gate.accepts(context, cancelled: true))
}

@Test func delayedPlayingAfterReplacementIsIgnored() {
    let firstRequest = UUID()
    let secondRequest = UUID()
    let oldGate = TestGate(generation: 1, requestID: firstRequest, owner: 1, requiresCommit: false)
    let box = ContextBox(makeContext(
        generation: 1,
        requestID: firstRequest,
        owner: 1,
        committedGeneration: 1
    ))
    let subject = PassthroughSubject<String, Never>()
    let recorder = PlaybackRecorder()
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: oldGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )

    box.value = makeContext(
        generation: 2,
        requestID: secondRequest,
        owner: 2,
        committedGeneration: 2
    )
    subject.send("playing-old")
    #expect(recorder.values.isEmpty)

    let newGate = TestGate(generation: 2, requestID: secondRequest, owner: 2, requiresCommit: false)
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: newGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )
    subject.send("playing-new")
    #expect(recorder.values == ["playing-new"])
}

@Test func delayedEndedAfterReplacementIsIgnored() {
    let firstRequest = UUID()
    let secondRequest = UUID()
    let oldGate = TestGate(generation: 1, requestID: firstRequest, owner: 1, requiresCommit: true)
    let box = ContextBox(makeContext(
        generation: 1,
        requestID: firstRequest,
        owner: 1,
        committedGeneration: 1
    ))
    let subject = PassthroughSubject<String, Never>()
    let recorder = PlaybackRecorder()
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: oldGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )

    box.value = makeContext(
        generation: 2,
        requestID: secondRequest,
        owner: 2,
        committedGeneration: 2
    )
    subject.send("ended-old")
    #expect(recorder.values.isEmpty)

    let newGate = TestGate(generation: 2, requestID: secondRequest, owner: 2, requiresCommit: true)
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: newGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )
    subject.send("ended-new")
    #expect(recorder.values == ["ended-new"])
}

@Test func delayedErrorAfterReplacementIsIgnored() {
    let firstRequest = UUID()
    let secondRequest = UUID()
    let oldGate = TestGate(generation: 1, requestID: firstRequest, owner: 1, requiresCommit: true)
    let box = ContextBox(makeContext(
        generation: 1,
        requestID: firstRequest,
        owner: 1,
        committedGeneration: 1
    ))
    let subject = PassthroughSubject<String, Never>()
    let recorder = PlaybackRecorder()
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: oldGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )

    box.value = makeContext(
        generation: 2,
        requestID: secondRequest,
        owner: 2,
        committedGeneration: 2
    )
    subject.send("error-old")
    #expect(recorder.values.isEmpty)

    let newGate = TestGate(generation: 2, requestID: secondRequest, owner: 2, requiresCommit: true)
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: newGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )
    subject.send("error-new")
    #expect(recorder.values == ["error-new"])
}

@Test func delayedPhaseAfterReplacementIsIgnored() {
    let firstRequest = UUID()
    let secondRequest = UUID()
    let oldGate = TestGate(generation: 1, requestID: firstRequest, owner: 1, requiresCommit: false)
    let box = ContextBox(makeContext(
        generation: 1,
        requestID: firstRequest,
        owner: 1,
        committedGeneration: 1
    ))
    let subject = PassthroughSubject<String, Never>()
    let recorder = PlaybackRecorder()
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: oldGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )

    box.value = makeContext(
        generation: 2,
        requestID: secondRequest,
        owner: 2,
        committedGeneration: 2
    )
    subject.send("phase-old")
    #expect(recorder.values.isEmpty)

    let newGate = TestGate(generation: 2, requestID: secondRequest, owner: 2, requiresCommit: false)
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: newGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )
    subject.send("phase-new")
    #expect(recorder.values == ["phase-new"])
}

@Test func cancelledSubscriptionWithQueuedEventRemainsRejected() {
    let firstRequest = UUID()
    let secondRequest = UUID()
    let oldGate = TestGate(generation: 1, requestID: firstRequest, owner: 1, requiresCommit: false)
    let box = ContextBox(makeContext(generation: 1, requestID: firstRequest, owner: 1))
    let subject = PassthroughSubject<String, Never>()
    let recorder = PlaybackRecorder()
    recorder.cancellables.append(
        subject.playbackSessionEvents(gate: oldGate, context: { box.value })
            .sink { recorder.values.append($0) }
    )
    recorder.cancellables.removeAll()

    box.value = makeContext(
        generation: 2,
        requestID: secondRequest,
        owner: 2,
        committedGeneration: 2
    )
    #expect(!oldGate.accepts(box.value))
    subject.send("queued-old")
    #expect(recorder.values.isEmpty)
}

@Test func currentValueReplayIsDroppedBeforeSessionFiltering() {
    let requestID = UUID()
    let gate = TestGate(generation: 1, requestID: requestID, owner: 1, requiresCommit: false)
    let box = ContextBox(makeContext(generation: 1, requestID: requestID, owner: 1))
    let subject = CurrentValueSubject<String, Never>("replayed-old-state")
    let recorder = PlaybackRecorder()
    recorder.cancellables.append(
        subject.dropFirst()
            .playbackSessionEvents(gate: gate, context: { box.value })
            .sink { recorder.values.append($0) }
    )
    #expect(recorder.values.isEmpty)

    subject.send("fresh-state")
    #expect(recorder.values == ["fresh-state"])
}
