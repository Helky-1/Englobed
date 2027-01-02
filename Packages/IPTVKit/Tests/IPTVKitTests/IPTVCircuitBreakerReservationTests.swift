import Foundation
import Testing
@testable import IPTVKit

private final class ReservationClock: @unchecked Sendable {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}

private actor ReservationSubmissionGate {
    private var started = false
    private var resumed = false
    private var startedContinuation: CheckedContinuation<Void, Never>?
    private var resumeContinuation: CheckedContinuation<Void, Never>?

    func beforeSubmit() async {
        started = true
        startedContinuation?.resume()
        startedContinuation = nil
        await withCheckedContinuation { continuation in
            if resumed {
                continuation.resume()
            } else {
                resumeContinuation = continuation
            }
        }
    }

    func waitUntilStarted() async {
        guard !started else { return }
        await withCheckedContinuation { continuation in
            startedContinuation = continuation
        }
    }

    func resumeSubmission() {
        resumed = true
        resumeContinuation?.resume()
        resumeContinuation = nil
    }
}

private func reservationBanEvent(
    _ statusCode: Int = 403,
    retryAfter: TimeInterval? = 60
) -> IPTVCircuitBreakerEvent {
    .failure(statusCode: statusCode, retryAfter: retryAfter, forceOpen: true)
}

private func reservationOrigin(
    owner: IPTVPlaybackLease.Owner?,
    providerId: String = "provider",
    resolutionID: UUID? = nil
) -> IPTVCircuitBreakerEventOrigin {
    IPTVCircuitBreakerEventOrigin(
        providerId: providerId,
        owner: owner,
        resolutionID: resolutionID
    )
}

private func updatePlaybackValidity(
    _ validity: IPTVCircuitBreakerEventValidity,
    owner: IPTVPlaybackLease.Owner,
    providerId: String = "provider",
    resolutionID: UUID? = nil
) {
    validity.updatePlayback(owner: owner, providerId: providerId)
    validity.updatePlayRequest(resolutionID: resolutionID)
}

@Test func reserved403IsVisibleToImmediateAllowRequest() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 1_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let sequence = breaker.reserveEvent()
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: reservationBanEvent(403), sequence: sequence, origin: origin)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(60)
    #expect(await breaker.allowRequest() == true)
}

@Test func reserved429IsVisibleToImmediateAllowRequest() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 2_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let sequence = breaker.reserveEvent()
    #expect(await breaker.allowRequest() == false)

    await breaker.record(
        sequencedEvent: reservationBanEvent(429, retryAfter: 10),
        sequence: sequence,
        origin: origin
    )
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(10)
    #expect(await breaker.allowRequest() == true)
}

@Test func delayedRelevantFailureIsNotLost() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 3_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let gate = ReservationSubmissionGate()

    let task = breaker.enqueue(
        reservationBanEvent(403),
        origin: reservationOrigin(owner: owner),
        beforeSubmit: { await gate.beforeSubmit() }
    )
    await gate.waitUntilStarted()
    #expect(await breaker.allowRequest() == false)

    await gate.resumeSubmission()
    await task.value
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(60)
    #expect(await breaker.allowRequest() == true)
}

@Test func delayedRelevantPrefetchFailureIsNotLost() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 3_500))
    let validity = IPTVCircuitBreakerEventValidity()
    let resolutionID = UUID()
    validity.updatePrefetch(resolutionID: resolutionID)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let gate = ReservationSubmissionGate()
    let origin = reservationOrigin(owner: nil, resolutionID: resolutionID)

    let task = breaker.enqueue(
        reservationBanEvent(429, retryAfter: 10),
        origin: origin,
        beforeSubmit: { await gate.beforeSubmit() }
    )
    await gate.waitUntilStarted()
    #expect(await breaker.allowRequest() == false)

    await gate.resumeSubmission()
    await task.value
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(10)
    #expect(await breaker.allowRequest() == true)
}

@Test func ownerInvalidatedWhileTaskIsDelayedSkipsFailure() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let firstOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let secondOwner = IPTVPlaybackLease.Owner(rawValue: 2)
    updatePlaybackValidity(validity, owner: firstOwner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let gate = ReservationSubmissionGate()

    let task = breaker.enqueue(
        reservationBanEvent(403),
        origin: reservationOrigin(owner: firstOwner),
        beforeSubmit: { await gate.beforeSubmit() }
    )
    await gate.waitUntilStarted()
    updatePlaybackValidity(validity, owner: secondOwner)
    await gate.resumeSubmission()
    await task.value

    #expect(await breaker.allowRequest() == true)
}

@Test func ownerInvalidatedAfterSubmissionBeforeApplicationSkipsBufferedFailure() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let firstOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let secondOwner = IPTVPlaybackLease.Owner(rawValue: 2)
    updatePlaybackValidity(validity, owner: firstOwner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)

    let missingSequence = breaker.reserveEvent()
    let bufferedSequence = breaker.reserveEvent()
    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: bufferedSequence,
        origin: reservationOrigin(owner: firstOwner)
    )
    updatePlaybackValidity(validity, owner: secondOwner)
    await breaker.abandonEvent(sequence: missingSequence)

    #expect(await breaker.allowRequest() == true)
}

@Test func prefetchInvalidatedWhileTaskIsDelayedSkipsFailure() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let resolutionID = UUID()
    validity.updatePrefetch(resolutionID: resolutionID)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let gate = ReservationSubmissionGate()
    let origin = reservationOrigin(owner: nil, resolutionID: resolutionID)

    let task = breaker.enqueue(
        reservationBanEvent(429),
        origin: origin,
        beforeSubmit: { await gate.beforeSubmit() }
    )
    await gate.waitUntilStarted()
    validity.updatePrefetch(resolutionID: nil)
    await gate.resumeSubmission()
    await task.value

    #expect(await breaker.allowRequest() == true)
}

@Test func prefetchInvalidatedAfterSubmissionBeforeApplicationSkipsBufferedFailure() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let resolutionID = UUID()
    validity.updatePrefetch(resolutionID: resolutionID)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: nil, resolutionID: resolutionID)

    let missingSequence = breaker.reserveEvent()
    let bufferedSequence = breaker.reserveEvent()
    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: bufferedSequence,
        origin: origin
    )
    validity.updatePrefetch(resolutionID: UUID())
    await breaker.abandonEvent(sequence: missingSequence)

    #expect(await breaker.allowRequest() == true)
}

@Test func cancelledTaskAbandonsReservationAndAllowsFollowingSequence() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let gate = ReservationSubmissionGate()
    let origin = reservationOrigin(owner: owner)

    let task = breaker.enqueue(
        reservationBanEvent(403),
        origin: origin,
        beforeSubmit: { await gate.beforeSubmit() }
    )
    await gate.waitUntilStarted()
    task.cancel()
    await gate.resumeSubmission()
    await task.value
    #expect(await breaker.allowRequest() == true)

    let nextSequence = breaker.reserveEvent()
    #expect(nextSequence == 2)
    await breaker.record(sequencedEvent: .success, sequence: nextSequence, origin: origin)
    #expect(await breaker.allowRequest() == true)
}

@Test func abandonedEventNeverSubmittedDoesNotBlockFollowingSequence() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let abandonedSequence = breaker.reserveEvent()
    let nextSequence = breaker.reserveEvent()
    await breaker.abandonEvent(sequence: abandonedSequence)
    await breaker.abandonEvent(sequence: abandonedSequence)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: .success, sequence: nextSequence, origin: origin)
    await breaker.abandonEvent(sequence: nextSequence)
    #expect(await breaker.allowRequest() == true)
}

@Test func reservedSuccessThenFailureAppliesInReservationOrderAfterLateSubmission() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 7_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let successSequence = breaker.reserveEvent()
    let failureSequence = breaker.reserveEvent()
    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: failureSequence,
        origin: origin
    )
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: .success, sequence: successSequence, origin: origin)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(60)
    #expect(await breaker.allowRequest() == true)
}

@Test func reservedFailureThenSuccessAppliesInReservationOrderAfterLateSubmission() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let failureSequence = breaker.reserveEvent()
    let successSequence = breaker.reserveEvent()
    await breaker.record(sequencedEvent: .success, sequence: successSequence, origin: origin)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: failureSequence,
        origin: origin
    )
    #expect(await breaker.allowRequest() == true)
}

@Test func providersKeepIndependentReservationsAndBreakerState() async {
    let firstValidity = IPTVCircuitBreakerEventValidity()
    let secondValidity = IPTVCircuitBreakerEventValidity()
    let firstOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let secondOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(firstValidity, owner: firstOwner, providerId: "first")
    updatePlaybackValidity(secondValidity, owner: secondOwner, providerId: "second")
    let first = IPTVCircuitBreaker(eventValidity: firstValidity)
    let second = IPTVCircuitBreaker(eventValidity: secondValidity)

    let firstSequence = first.reserveEvent()
    let secondSequence = second.reserveEvent()
    #expect(firstSequence == 1)
    #expect(secondSequence == 1)
    #expect(await first.allowRequest() == false)
    #expect(await second.allowRequest() == false)

    await second.abandonEvent(sequence: secondSequence)
    #expect(await first.allowRequest() == false)
    #expect(await second.allowRequest() == true)

    await first.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: firstSequence,
        origin: reservationOrigin(owner: firstOwner, providerId: "first")
    )
    #expect(await first.allowRequest() == false)
    #expect(await second.allowRequest() == true)
}

@Test func sequencedFailurePreservesDefaultCooldown() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 4_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(
        failureThreshold: 1,
        defaultCooldown: 60,
        now: { clock.now },
        eventValidity: validity
    )
    let sequence = breaker.reserveEvent()

    await breaker.record(
        sequencedEvent: .failure(statusCode: 500, retryAfter: nil, forceOpen: false),
        sequence: sequence,
        origin: reservationOrigin(owner: owner)
    )
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(59)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(1)
    #expect(await breaker.allowRequest() == true)
}

@Test func sequencedFailurePreservesRetryAfter() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 5_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(
        defaultCooldown: 60,
        now: { clock.now },
        eventValidity: validity
    )
    let sequence = breaker.reserveEvent()

    await breaker.record(
        sequencedEvent: reservationBanEvent(429, retryAfter: 5),
        sequence: sequence,
        origin: reservationOrigin(owner: owner)
    )
    clock.now = clock.now.addingTimeInterval(4)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(1)
    #expect(await breaker.allowRequest() == true)
}

@Test func concurrentTasksApplySuccessAndFailureInReservationOrder() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 8_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let successGate = ReservationSubmissionGate()
    let failureGate = ReservationSubmissionGate()
    let origin = reservationOrigin(owner: owner)

    let successTask = breaker.enqueue(
        .success,
        origin: origin,
        beforeSubmit: { await successGate.beforeSubmit() }
    )
    let failureTask = breaker.enqueue(
        reservationBanEvent(403),
        origin: origin,
        beforeSubmit: { await failureGate.beforeSubmit() }
    )
    await successGate.waitUntilStarted()
    await failureGate.waitUntilStarted()

    await failureGate.resumeSubmission()
    await failureTask.value
    #expect(await breaker.allowRequest() == false)

    await successGate.resumeSubmission()
    await successTask.value
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(60)
    #expect(await breaker.allowRequest() == true)
}

@Test func duplicateSubmissionIsIgnored() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 6_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(
        failureThreshold: 2,
        now: { clock.now },
        eventValidity: validity
    )
    let origin = reservationOrigin(owner: owner)
    let failure = IPTVCircuitBreakerEvent.failure(
        statusCode: 500,
        retryAfter: nil,
        forceOpen: false
    )

    let firstSequence = breaker.reserveEvent()
    await breaker.record(sequencedEvent: failure, sequence: firstSequence, origin: origin)
    await breaker.record(sequencedEvent: failure, sequence: firstSequence, origin: origin)
    #expect(await breaker.allowRequest() == true)

    let secondSequence = breaker.reserveEvent()
    await breaker.record(sequencedEvent: failure, sequence: secondSequence, origin: origin)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(60)
    #expect(await breaker.allowRequest() == true)
}

@Test func providerChangeInvalidatesBufferedOwnerEvent() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner, providerId: "first")
    let breaker = IPTVCircuitBreaker(eventValidity: validity)

    let missingSequence = breaker.reserveEvent()
    let bufferedSequence = breaker.reserveEvent()
    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: bufferedSequence,
        origin: reservationOrigin(owner: owner, providerId: "first")
    )
    updatePlaybackValidity(validity, owner: owner, providerId: "second")
    await breaker.abandonEvent(sequence: missingSequence)

    #expect(await breaker.allowRequest() == true)
}

@Test func concurrentReserveEventProducesUniqueSequences() async {
    let breaker = IPTVCircuitBreaker()
    let count = 200
    let lock = NSLock()
    var sequences: [UInt64] = []

    DispatchQueue.concurrentPerform(iterations: count) { _ in
        let sequence = breaker.reserveEvent()
        lock.lock()
        sequences.append(sequence)
        lock.unlock()
    }

    #expect(sequences.count == count)
    #expect(Set(sequences).count == count)
    #expect(sequences.min() == 1)
    #expect(sequences.max() == UInt64(count))
}

@Test func abandonAlreadyDrainedSequenceIsNoOp() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let sequence = breaker.reserveEvent()
    await breaker.record(sequencedEvent: .success, sequence: sequence, origin: origin)
    #expect(await breaker.allowRequest() == true)

    await breaker.abandonEvent(sequence: sequence)
    await breaker.abandonEvent(sequence: sequence)
    #expect(await breaker.allowRequest() == true)

    let next = breaker.reserveEvent()
    #expect(next == 2)
    await breaker.abandonEvent(sequence: next)
    #expect(await breaker.allowRequest() == true)
}

@Test func reservedSequencesAreNeverReusedAfterAbandon() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)

    let first = breaker.reserveEvent()
    #expect(first == 1)
    await breaker.abandonEvent(sequence: first)
    #expect(await breaker.allowRequest() == true)

    let second = breaker.reserveEvent()
    #expect(second == 2)
    let third = breaker.reserveEvent()
    #expect(third == 3)
    await breaker.abandonEvent(sequence: second)
    await breaker.abandonEvent(sequence: third)
    #expect(await breaker.allowRequest() == true)

    let fourth = breaker.reserveEvent()
    #expect(fourth == 4)
    await breaker.abandonEvent(sequence: fourth)
}

@Test func unreservedSequenceSubmissionIsRejectedAndDoesNotBlockDrain() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: 999,
        origin: origin
    )
    #expect(await breaker.allowRequest() == true)

    let sequence = breaker.reserveEvent()
    #expect(sequence == 1)
    await breaker.record(sequencedEvent: .success, sequence: sequence, origin: origin)
    #expect(await breaker.allowRequest() == true)
}

@Test func arbitraryFutureSequenceSubmissionIsRejectedWithoutCreatingHole() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    await breaker.record(sequencedEvent: .success, sequence: 3, origin: origin)
    await breaker.record(sequencedEvent: .success, sequence: 1, origin: origin)
    await breaker.record(sequencedEvent: .success, sequence: 2, origin: origin)
    #expect(await breaker.allowRequest() == true)

    let first = breaker.reserveEvent()
    let second = breaker.reserveEvent()
    #expect(first == 1)
    #expect(second == 2)
    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: second,
        origin: origin
    )
    #expect(await breaker.allowRequest() == false)
    await breaker.record(sequencedEvent: .success, sequence: first, origin: origin)
    #expect(await breaker.allowRequest() == false)
}

@Test func consumedSequenceResubmissionIsRejected() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let sequence = breaker.reserveEvent()
    await breaker.record(sequencedEvent: .success, sequence: sequence, origin: origin)
    #expect(await breaker.allowRequest() == true)

    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: sequence,
        origin: origin
    )
    #expect(await breaker.allowRequest() == true)
}

@Test func doubleAbandonIsSafeAndNextReservationProceeds() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let first = breaker.reserveEvent()
    await breaker.abandonEvent(sequence: first)
    await breaker.abandonEvent(sequence: first)
    #expect(await breaker.allowRequest() == true)

    let second = breaker.reserveEvent()
    #expect(second == 2)
    await breaker.record(sequencedEvent: .success, sequence: second, origin: origin)
    #expect(await breaker.allowRequest() == true)
}

@Test func outOfOrderDeliveryOfReservedSequencesAppliesInReservationOrder() async {
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(failureThreshold: 1, eventValidity: validity)
    let origin = reservationOrigin(owner: owner)

    let failureSequence = breaker.reserveEvent()
    let successSequence = breaker.reserveEvent()

    await breaker.record(sequencedEvent: .success, sequence: successSequence, origin: origin)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(
        sequencedEvent: reservationBanEvent(403),
        sequence: failureSequence,
        origin: origin
    )
    #expect(await breaker.allowRequest() == true)
}

@Test func cancelledThenSubmittedSequenceAppliesSkipNotOriginalEvent() async {
    let clock = ReservationClock(Date(timeIntervalSince1970: 9_000))
    let validity = IPTVCircuitBreakerEventValidity()
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    updatePlaybackValidity(validity, owner: owner)
    let breaker = IPTVCircuitBreaker(now: { clock.now }, eventValidity: validity)
    let gate = ReservationSubmissionGate()
    let origin = reservationOrigin(owner: owner)

    let task = breaker.enqueue(
        reservationBanEvent(403),
        origin: origin,
        beforeSubmit: { await gate.beforeSubmit() }
    )
    await gate.waitUntilStarted()
    task.cancel()
    await gate.resumeSubmission()
    await task.value

    #expect(await breaker.allowRequest() == true)

    clock.now = clock.now.addingTimeInterval(120)
    #expect(await breaker.allowRequest() == true)
}
