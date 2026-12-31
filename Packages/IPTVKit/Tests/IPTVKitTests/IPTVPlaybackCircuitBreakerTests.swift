import Foundation
import Testing
@testable import IPTVKit

/// Tests du coupe-circuit de lecture `IPTVPlaybackCircuitBreaker` (MainActor) et de
/// `IPTVCircuitBreakerEventValidity`. Migrés depuis `IPTVCircuitBreakerReservationTests`
/// : le séquenceur à réservations et les Tasks non structurées ont été supprimés ;
/// l'enregistrement est désormais synchrone et atomique sur le MainActor.
/// Aucun `Task.sleep` : les courses sont contrôlées par des gates déterministes.

private let t0 = Date(timeIntervalSince1970: 30_000)

private func banEvent(
    _ statusCode: Int? = 403,
    retryAfter: TimeInterval? = nil
) -> IPTVCircuitBreakerEvent {
    .failure(statusCode: statusCode, retryAfter: retryAfter, forceOpen: true)
}

private func ordinaryFailureEvent(_ statusCode: Int? = 500) -> IPTVCircuitBreakerEvent {
    .failure(statusCode: statusCode, retryAfter: nil, forceOpen: false)
}

private func makeOrigin(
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

@MainActor
private func makeValidity(
    owner: IPTVPlaybackLease.Owner,
    providerId: String = "provider"
) -> IPTVCircuitBreakerEventValidity {
    let validity = IPTVCircuitBreakerEventValidity()
    validity.updatePlayback(owner: owner, providerId: providerId)
    return validity
}

/// Gate déterministe : suspend une tâche jusqu'à `resume()`, sans `Task.sleep`.
private actor PlaybackTestGate {
    private var waiting = false
    private var resumed = false
    private var onWaiting: CheckedContinuation<Void, Never>?
    private var waitContinuation: CheckedContinuation<Void, Never>?

    func wait() async {
        waiting = true
        onWaiting?.resume()
        onWaiting = nil
        await withCheckedContinuation { continuation in
            if resumed {
                continuation.resume()
            } else {
                waitContinuation = continuation
            }
        }
    }

    func waitUntilWaiting() async {
        guard !waiting else { return }
        await withCheckedContinuation { continuation in
            onWaiting = continuation
        }
    }

    func resume() {
        resumed = true
        waitContinuation?.resume()
        waitContinuation = nil
    }
}

/// Signal unidirectionnel déterministe (une tâche signale, le test attend).
private actor PlaybackProbe {
    private var pinged = false
    private var continuation: CheckedContinuation<Void, Never>?

    func ping() {
        pinged = true
        continuation?.resume()
        continuation = nil
    }

    func waitForPing() async {
        guard !pinged else { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
}

@Test @MainActor func validFailure403TripsImmediatelyAndCooldownExpires() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(banEvent(403), origin: makeOrigin(owner: owner), now: t0)
    #expect(breaker.allowRequest(now: t0) == false)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(59)) == false)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(60)) == true)
}

@Test @MainActor func validFailure429RespectsRetryAfter() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(banEvent(429, retryAfter: 10), origin: makeOrigin(owner: owner), now: t0)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(9)) == false)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(10)) == true)
}

@Test @MainActor func relevantFailureIsAppliedSynchronously() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(banEvent(403), origin: makeOrigin(owner: owner), now: t0)
    // Visible immédiatement au retour de l'appel : aucune Task, aucun backlog.
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func relevantPrefetchFailureIsAppliedSynchronously() {
    let validity = IPTVCircuitBreakerEventValidity()
    let resolutionID = UUID()
    validity.updatePrefetch(resolutionID: resolutionID)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(
        banEvent(429, retryAfter: 10),
        origin: makeOrigin(owner: nil, resolutionID: resolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == false)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(10)) == true)
}

@Test @MainActor func staleOwnerEventIsIgnored() {
    let firstOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let secondOwner = IPTVPlaybackLease.Owner(rawValue: 2)
    let validity = makeValidity(owner: firstOwner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    validity.updatePlayback(owner: secondOwner, providerId: "provider")
    breaker.record(banEvent(), origin: makeOrigin(owner: firstOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)
}

@Test @MainActor func appliedMutationPersistsAfterOwnerChangeAndStaleOriginIsRejected() {
    let firstOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let secondOwner = IPTVPlaybackLease.Owner(rawValue: 2)
    let validity = makeValidity(owner: firstOwner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(banEvent(), origin: makeOrigin(owner: firstOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == false)

    validity.updatePlayback(owner: secondOwner, providerId: "provider")
    // La mutation déjà engagée n'est pas annulée rétroactivement.
    #expect(breaker.allowRequest(now: t0) == false)

    breaker.record(.success, origin: makeOrigin(owner: firstOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == false)

    breaker.record(.success, origin: makeOrigin(owner: secondOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
}

@Test @MainActor func stalePrefetchEventIsIgnored() {
    let validity = IPTVCircuitBreakerEventValidity()
    let resolutionID = UUID()
    validity.updatePrefetch(resolutionID: resolutionID)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    validity.updatePrefetch(resolutionID: nil)
    breaker.record(
        banEvent(429),
        origin: makeOrigin(owner: nil, resolutionID: resolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == true)
}

@Test @MainActor func appliedPrefetchMutationPersistsAfterInvalidation() {
    let validity = IPTVCircuitBreakerEventValidity()
    let firstResolutionID = UUID()
    validity.updatePrefetch(resolutionID: firstResolutionID)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(
        banEvent(429),
        origin: makeOrigin(owner: nil, resolutionID: firstResolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == false)

    validity.updatePrefetch(resolutionID: nil)
    breaker.record(
        .success,
        origin: makeOrigin(owner: nil, resolutionID: firstResolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == false)

    let secondResolutionID = UUID()
    validity.updatePrefetch(resolutionID: secondResolutionID)
    breaker.record(
        .success,
        origin: makeOrigin(owner: nil, resolutionID: secondResolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == true)
}

@Test @MainActor func cancelledTaskBeforeEntryAppliesNothingThenFollowingEventApplies() async {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)
    let gate = PlaybackTestGate()

    let task = Task { @MainActor in
        await gate.wait()
        breaker.record(banEvent(), origin: origin, now: t0)
    }
    await gate.waitUntilWaiting()
    task.cancel()
    await gate.resume()
    await task.value

    // Annulation observée à l'entrée : aucun événement réservé ni appliqué.
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)

    // Un événement suivant n'est jamais bloqué par l'événement annulé.
    breaker.record(banEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func eventAcceptedBeforeCancellationRemainsApplied() async {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)
    let probe = PlaybackProbe()
    let gate = PlaybackTestGate()

    let task = Task { @MainActor in
        breaker.record(banEvent(), origin: origin, now: t0)
        await probe.ping()
        await gate.wait()
    }
    await probe.waitForPing()
    task.cancel()
    await gate.resume()
    await task.value

    // Événement accepté après le contrôle d'entrée : logiquement antérieur à
    // l'annulation ultérieure, la mutation déjà engagée est conservée.
    #expect(breaker.allowRequest(now: t0) == false)
    #expect(breaker.failureCount == 3)
}

@Test @MainActor func noPendingStateRemainsAfterPublicCalls() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)

    breaker.record(banEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == false)

    breaker.record(.success, origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)

    breaker.record(.skip, origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)
}

@Test @MainActor func successThenFailureAppliesInCallOrder() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)

    breaker.record(.success, origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)

    breaker.record(banEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func failureThenSuccessAppliesInCallOrder() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)

    breaker.record(banEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == false)

    breaker.record(.success, origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
}

@Test @MainActor func independentInstancesDoNotShareState() {
    let firstOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let secondOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let firstValidity = makeValidity(owner: firstOwner, providerId: "first")
    let secondValidity = makeValidity(owner: secondOwner, providerId: "second")
    let first = IPTVPlaybackCircuitBreaker(validity: firstValidity)
    let second = IPTVPlaybackCircuitBreaker(validity: secondValidity)

    first.record(banEvent(403), origin: makeOrigin(owner: firstOwner, providerId: "first"), now: t0)
    #expect(first.allowRequest(now: t0) == false)
    #expect(second.allowRequest(now: t0) == true)

    second.record(banEvent(509), origin: makeOrigin(owner: secondOwner, providerId: "second"), now: t0)
    #expect(first.allowRequest(now: t0) == false)
    #expect(second.allowRequest(now: t0) == false)

    first.record(.success, origin: makeOrigin(owner: firstOwner, providerId: "first"), now: t0)
    #expect(first.allowRequest(now: t0) == true)
    #expect(second.allowRequest(now: t0) == false)
}

@Test @MainActor func ordinaryFailureUsesDefaultCooldown() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(
        failureThreshold: 1,
        defaultCooldown: 60,
        validity: validity
    )

    breaker.record(ordinaryFailureEvent(), origin: makeOrigin(owner: owner), now: t0)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(59)) == false)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(60)) == true)
}

@Test @MainActor func retryAfterTakesPriorityOverDefaultCooldown() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(
        defaultCooldown: 60,
        validity: validity
    )

    breaker.record(banEvent(429, retryAfter: 5), origin: makeOrigin(owner: owner), now: t0)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(4)) == false)
    #expect(breaker.allowRequest(now: t0.addingTimeInterval(5)) == true)
}

@Test @MainActor func concurrentTasksApplyInExecutionOrder() async {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)
    let successGate = PlaybackTestGate()
    let failureGate = PlaybackTestGate()

    let successTask = Task { @MainActor in
        await successGate.wait()
        breaker.record(.success, origin: origin, now: t0)
    }
    let failureTask = Task { @MainActor in
        await failureGate.wait()
        breaker.record(banEvent(), origin: origin, now: t0)
    }
    await successGate.waitUntilWaiting()
    await failureGate.waitUntilWaiting()

    await successGate.resume()
    await successTask.value
    #expect(breaker.allowRequest(now: t0) == true)

    await failureGate.resume()
    await failureTask.value
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func repeatedIdenticalFailuresEachApply() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(
        failureThreshold: 2,
        validity: validity
    )
    let origin = makeOrigin(owner: owner)

    breaker.record(ordinaryFailureEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)

    breaker.record(ordinaryFailureEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == false)
    #expect(breaker.failureCount == 2)
}

@Test @MainActor func providerChangeInvalidatesOwnerEvent() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner, providerId: "first")
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(
        banEvent(),
        origin: makeOrigin(owner: owner, providerId: "second"),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == true)

    validity.updatePlayback(owner: owner, providerId: "second")
    breaker.record(
        banEvent(),
        origin: makeOrigin(owner: owner, providerId: "second"),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func eventAfterResetIsRejectedThenNewIdentityApplies() {
    let oldOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: oldOwner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    validity.updateGeneration(UUID())

    breaker.record(banEvent(), origin: makeOrigin(owner: oldOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)

    let newOwner = IPTVPlaybackLease.Owner(rawValue: 2)
    validity.updatePlayback(owner: newOwner, providerId: "provider")
    breaker.record(banEvent(), origin: makeOrigin(owner: newOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func resetDuringResolutionRejectsLateResult() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let resolutionID = UUID()
    let validity = makeValidity(owner: owner)
    validity.updatePlayRequest(resolutionID: resolutionID)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let lateOrigin = makeOrigin(owner: owner, resolutionID: resolutionID)

    validity.updateGeneration(UUID())

    breaker.record(banEvent(), origin: lateOrigin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)
}

@Test @MainActor func lateAntiBanEventAfterReleaseStillApplied() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let resolutionID = UUID()
    let validity = makeValidity(owner: owner)
    validity.updatePlayRequest(resolutionID: resolutionID)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    // `releasePlayback` / `endPlayback` ne touchent pas la validité : l'identité
    // nécessaire à la validation d'un résultat anti-ban tardif est conservée.
    breaker.record(
        banEvent(),
        origin: makeOrigin(owner: owner, resolutionID: resolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func newPlaybackBeforeOldEventArrives() {
    let oldOwner = IPTVPlaybackLease.Owner(rawValue: 1)
    let newOwner = IPTVPlaybackLease.Owner(rawValue: 2)
    let validity = makeValidity(owner: oldOwner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    validity.updatePlayback(owner: newOwner, providerId: "provider")

    breaker.record(banEvent(), origin: makeOrigin(owner: oldOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == true)

    breaker.record(banEvent(), origin: makeOrigin(owner: newOwner), now: t0)
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func skipEventDoesNotMutateState() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(.skip, origin: makeOrigin(owner: owner), now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)
    #expect(breaker.openUntil == nil)
}

@Test @MainActor func stalePlayRequestResolutionIsIgnored() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let currentResolutionID = UUID()
    let validity = makeValidity(owner: owner)
    validity.updatePlayRequest(resolutionID: currentResolutionID)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    breaker.record(
        banEvent(),
        origin: makeOrigin(owner: owner, resolutionID: UUID()),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == true)

    breaker.record(
        banEvent(),
        origin: makeOrigin(owner: owner, resolutionID: currentResolutionID),
        now: t0
    )
    #expect(breaker.allowRequest(now: t0) == false)
}

@Test @MainActor func validSuccessRearmsOpenBreaker() {
    let owner = IPTVPlaybackLease.Owner(rawValue: 1)
    let validity = makeValidity(owner: owner)
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)
    let origin = makeOrigin(owner: owner)

    breaker.record(banEvent(), origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == false)

    breaker.record(.success, origin: origin, now: t0)
    #expect(breaker.allowRequest(now: t0) == true)
    #expect(breaker.failureCount == 0)
}

@Test @MainActor func stress100Events() {
    runStress(eventCount: 100)
}

@Test @MainActor func stress1000Events() {
    runStress(eventCount: 1_000)
}

/// Rafale déterministe : succès/échecs alternés, changements d'identité et
/// événements tardifs d'anciens owners injectés. Aucun deadlock (le test
/// termine), état final cohérent, aucun pending résiduel. Ce test de stress
/// n'est pas une preuve absolue d'absence de course.
@MainActor
private func runStress(eventCount: Int) {
    let validity = IPTVCircuitBreakerEventValidity()
    var owner = IPTVPlaybackLease.Owner(rawValue: 1)
    validity.updatePlayback(owner: owner, providerId: "provider")
    let breaker = IPTVPlaybackCircuitBreaker(validity: validity)

    for index in 0..<eventCount {
        if index % 250 == 249, index + 1 < eventCount {
            let previousOwner = owner
            owner = IPTVPlaybackLease.Owner(rawValue: owner.rawValue + 1)
            validity.updatePlayback(owner: owner, providerId: "provider")
            breaker.record(
                banEvent(),
                origin: makeOrigin(owner: previousOwner),
                now: t0
            )
        }
        let origin = makeOrigin(owner: owner)
        if index % 2 == 0 {
            breaker.record(.success, origin: origin, now: t0)
        } else {
            breaker.record(ordinaryFailureEvent(), origin: origin, now: t0)
        }
    }

    // Dernier événement = échec ordinaire précédé d'un succès : compteur à 1,
    // jamais trois échecs consécutifs, breaker jamais ouvert.
    #expect(breaker.failureCount == 1)
    #expect(breaker.openUntil == nil)
    #expect(breaker.allowRequest(now: t0) == true)
}
