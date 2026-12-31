import Foundation
import Testing
@testable import IPTVKit

/// Tests des règles métier du noyau pur `IPTVCircuitBreakerCore`.
/// Synchrones et déterministes : chaque opération temporelle reçoit une `Date`
/// contrôlée. Migrés depuis `IPTVCircuitBreakerSequencingTests` (le séquenceur
/// a été supprimé : l'ordre d'application est désormais l'ordre d'appel).

private let t0 = Date(timeIntervalSince1970: 10_000)

private func ordinaryFailure(
    _ core: inout IPTVCircuitBreakerCore,
    at date: Date = t0,
    statusCode: Int? = 500
) {
    core.recordFailure(
        statusCode: statusCode,
        retryAfter: nil,
        forceOpen: false,
        now: date
    )
}

@Test func threeOrdinaryFailuresOpenBreaker() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    ordinaryFailure(&core)
    ordinaryFailure(&core)
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == true)
    #expect(core.failureCount == 2)

    ordinaryFailure(&core)
    allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.failureCount == 3)
}

@Test func ordinaryFailureBelowThresholdDoesNotOpen() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    ordinaryFailure(&core)
    let allowed = core.allowRequest(now: t0)
    #expect(allowed == true)
    #expect(core.openUntil == nil)
}

@Test func successAfterOpenRearmsBreaker() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: 403, retryAfter: nil, forceOpen: false, now: t0)
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == false)

    core.recordSuccess()
    allowed = core.allowRequest(now: t0)
    #expect(allowed == true)
    #expect(core.failureCount == 0)
    #expect(core.openUntil == nil)
}

@Test func successResetsFailureCount() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    ordinaryFailure(&core)
    ordinaryFailure(&core)
    core.recordSuccess()
    ordinaryFailure(&core)
    ordinaryFailure(&core)
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == true)

    ordinaryFailure(&core)
    allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
}

@Test func http403TripsImmediately() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: 403, retryAfter: nil, forceOpen: false, now: t0)
    let allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.openUntil == t0.addingTimeInterval(60))
    #expect(core.failureCount == 3)
}

@Test func http429TripsImmediately() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: 429, retryAfter: nil, forceOpen: false, now: t0)
    let allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.openUntil == t0.addingTimeInterval(60))
}

@Test func http509TripsImmediately() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: 509, retryAfter: nil, forceOpen: false, now: t0)
    let allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.openUntil == t0.addingTimeInterval(60))
}

@Test func maxConnectionsForceOpenTripsImmediately() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: nil, retryAfter: nil, forceOpen: true, now: t0)
    let allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.openUntil == t0.addingTimeInterval(60))
}

@Test func retryAfterTakesPriorityOverDefaultCooldown() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: 429, retryAfter: 5, forceOpen: false, now: t0)
    #expect(core.openUntil == t0.addingTimeInterval(5))

    var allowed = core.allowRequest(now: t0.addingTimeInterval(4))
    #expect(allowed == false)
    allowed = core.allowRequest(now: t0.addingTimeInterval(5))
    #expect(allowed == true)
}

@Test func ordinaryFailureUsesDefaultCooldown() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 1, defaultCooldown: 60)
    ordinaryFailure(&core)
    #expect(core.openUntil == t0.addingTimeInterval(60))

    var allowed = core.allowRequest(now: t0.addingTimeInterval(59))
    #expect(allowed == false)
    allowed = core.allowRequest(now: t0.addingTimeInterval(60))
    #expect(allowed == true)
}

@Test func cooldownExpiryPreservesFailureCount() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    ordinaryFailure(&core)
    ordinaryFailure(&core)
    ordinaryFailure(&core)
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == false)

    let afterCooldown = t0.addingTimeInterval(61)
    allowed = core.allowRequest(now: afterCooldown)
    #expect(allowed == true)
    #expect(core.failureCount == 3)

    ordinaryFailure(&core, at: afterCooldown)
    allowed = core.allowRequest(now: afterCooldown)
    #expect(allowed == false)
}

@Test func independentInstancesDoNotShareState() {
    var first = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    var second = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    first.recordFailure(statusCode: 403, retryAfter: nil, forceOpen: false, now: t0)
    let firstAllowed = first.allowRequest(now: t0)
    let secondAllowed = second.allowRequest(now: t0)
    #expect(firstAllowed == false)
    #expect(secondAllowed == true)

    second.recordSuccess()
    let secondAfterSuccess = second.allowRequest(now: t0)
    #expect(secondAfterSuccess == true)
    let firstStillOpen = first.allowRequest(now: t0)
    #expect(firstStillOpen == false)
}

@Test func failureThenSuccessAppliesInCallOrder() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordFailure(statusCode: 429, retryAfter: 60, forceOpen: true, now: t0)
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == false)

    core.recordSuccess()
    allowed = core.allowRequest(now: t0)
    #expect(allowed == true)
}

@Test func successThenFailureAppliesInCallOrder() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 3, defaultCooldown: 60)
    core.recordSuccess()
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == true)

    core.recordFailure(statusCode: 429, retryAfter: 60, forceOpen: true, now: t0)
    allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
}

@Test func successiveOrdinaryFailuresAccumulateInCallOrder() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 2, defaultCooldown: 60)
    ordinaryFailure(&core)
    var allowed = core.allowRequest(now: t0)
    #expect(allowed == true)

    ordinaryFailure(&core)
    allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.failureCount == 2)
}

@Test func repeatedIdenticalFailuresEachApply() {
    var core = IPTVCircuitBreakerCore(failureThreshold: 2, defaultCooldown: 60)
    ordinaryFailure(&core)
    ordinaryFailure(&core)
    let allowed = core.allowRequest(now: t0)
    #expect(allowed == false)
    #expect(core.failureCount == 2)
}
