import Foundation
import Testing
@testable import IPTVKit

private final class BreakerClock: @unchecked Sendable {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}

private func banEvent(
    _ code: Int? = 429,
    retryAfter: TimeInterval? = 60
) -> IPTVCircuitBreakerEvent {
    .failure(statusCode: code, retryAfter: retryAfter, forceOpen: true)
}

@Test func successCreatedBeforeFailureIsAppliedFirstDespiteLateExecution() async {
    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await breaker.record(sequencedEvent: banEvent(), sequence: 2)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: .success, sequence: 1)
    #expect(await breaker.allowRequest() == false)
}

@Test func failureCreatedBeforeSuccessIsAppliedFirstDespiteLateExecution() async {
    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await breaker.record(sequencedEvent: .success, sequence: 2)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: banEvent(), sequence: 1)
    #expect(await breaker.allowRequest() == true)
}

@Test func successiveFailuresAreNotLostWhenDeliveredOutOfOrder() async {
    let breaker = IPTVCircuitBreaker(failureThreshold: 2, defaultCooldown: 60)
    let failure = IPTVCircuitBreakerEvent.failure(
        statusCode: 500,
        retryAfter: nil,
        forceOpen: false
    )
    await breaker.record(sequencedEvent: failure, sequence: 2)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: failure, sequence: 1)
    #expect(await breaker.allowRequest() == false)
}

@Test func supersededOwnerSkipDoesNotBlockFollowingEvent() async {
    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await breaker.record(sequencedEvent: banEvent(), sequence: 2)
    await breaker.record(sequencedEvent: .skip, sequence: 1)
    #expect(await breaker.allowRequest() == false)

    await breaker.record(sequencedEvent: .success, sequence: 3)
    #expect(await breaker.allowRequest() == true)
}

@Test func providersHaveIndependentEventSequences() async {
    let first = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    let second = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await first.record(sequencedEvent: banEvent(403), sequence: 1)
    await second.record(sequencedEvent: .success, sequence: 1)
    #expect(await first.allowRequest() == false)
    #expect(await second.allowRequest() == true)

    await second.record(sequencedEvent: banEvent(509), sequence: 2)
    #expect(await first.allowRequest() == false)
    #expect(await second.allowRequest() == false)
}

@Test func sequencedFailurePreservesCooldown() async {
    let clock = BreakerClock(Date(timeIntervalSince1970: 10_000))
    let breaker = IPTVCircuitBreaker(
        failureThreshold: 3,
        defaultCooldown: 60,
        now: { clock.now }
    )
    await breaker.record(sequencedEvent: banEvent(429, retryAfter: 10), sequence: 1)
    #expect(await breaker.allowRequest() == false)

    clock.now = clock.now.addingTimeInterval(10)
    #expect(await breaker.allowRequest() == true)
}
