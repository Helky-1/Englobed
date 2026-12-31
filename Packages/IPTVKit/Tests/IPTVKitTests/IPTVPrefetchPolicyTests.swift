import Foundation
import Testing
@testable import IPTVKit

private struct MessageError: Error, LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private func applyBreakerEvent(
    _ event: IPTVCircuitBreakerEvent,
    to breaker: IPTVCircuitBreaker
) async {
    switch event {
    case .success:
        await breaker.recordSuccess()
    case .failure(let statusCode, let retryAfter, let forceOpen):
        await breaker.recordFailure(
            statusCode: statusCode,
            retryAfter: retryAfter,
            forceOpen: forceOpen
        )
    case .skip:
        break
    }
}

private func expectPrefetchStatusIsRecorded(_ code: Int) async throws {
    let resolutionID = UUID()
    let event = try #require(IPTVPrefetchPolicy.breakerEvent(
        for: IPTVError.httpStatus(code),
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: false
    ))
    #expect(event == .failure(statusCode: code, retryAfter: nil, forceOpen: true))

    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await applyBreakerEvent(event, to: breaker)
    #expect(await breaker.allowRequest() == false)
}

@Test func prefetch403IsRecorded() async throws {
    try await expectPrefetchStatusIsRecorded(403)
}

@Test func prefetch429IsRecorded() async throws {
    try await expectPrefetchStatusIsRecorded(429)
}

@Test func prefetch509IsRecorded() async throws {
    try await expectPrefetchStatusIsRecorded(509)
}

@Test func prefetchMaxConnectionsIsRecorded() async throws {
    let resolutionID = UUID()
    let error = MessageError(message: "Max connections reached")
    let event = try #require(IPTVPrefetchPolicy.breakerEvent(
        for: error,
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: false
    ))
    #expect(event == .failure(statusCode: nil, retryAfter: nil, forceOpen: true))

    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await applyBreakerEvent(event, to: breaker)
    #expect(await breaker.allowRequest() == false)
}

@Test func transientPrefetchErrorDoesNotTripBreaker() async {
    let resolutionID = UUID()
    let error = MessageError(message: "Temporary network failure")
    let event = IPTVPrefetchPolicy.breakerEvent(
        for: error,
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: false
    )
    #expect(event == nil)

    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    #expect(await breaker.allowRequest() == true)
}

@Test func cancelledPrefetchErrorIsIgnored() {
    let resolutionID = UUID()
    let event = IPTVPrefetchPolicy.breakerEvent(
        for: IPTVError.httpStatus(403),
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: true
    )
    #expect(event == nil)
}

@Test func stalePrefetchResponseIsIgnored() async {
    let resolutionID = UUID()
    let event = IPTVPrefetchPolicy.breakerEvent(
        for: IPTVError.httpStatus(429),
        resolutionID: resolutionID,
        latestResolutionID: UUID(),
        cancelled: false
    )
    #expect(event == nil)

    let breaker = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    #expect(await breaker.allowRequest() == true)
}

@Test func prefetchEvaluationDoesNotReplaceActiveOwner() {
    let activeOwner = IPTVPlaybackLease.Owner(rawValue: 7)
    var lease = IPTVPlaybackLease()
    _ = lease.begin(owner: activeOwner, providerId: "a")
    _ = lease.didOpen(owner: activeOwner, providerId: "a")
    let before = lease
    let resolutionID = UUID()

    #expect(IPTVPrefetchPolicy.shouldApplySuccess(
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: false
    ))
    _ = IPTVPrefetchPolicy.breakerEvent(
        for: IPTVError.httpStatus(403),
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: false
    )
    #expect(lease == before)
    #expect(lease.owner == activeOwner)
    #expect(lease.holdsSlot)
}

@Test func prefetchSuccessIsAppliedOnlyWhileCurrent() {
    let resolutionID = UUID()
    #expect(IPTVPrefetchPolicy.shouldApplySuccess(
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: false
    ))
    #expect(!IPTVPrefetchPolicy.shouldApplySuccess(
        resolutionID: resolutionID,
        latestResolutionID: UUID(),
        cancelled: false
    ))
    #expect(!IPTVPrefetchPolicy.shouldApplySuccess(
        resolutionID: resolutionID,
        latestResolutionID: resolutionID,
        cancelled: true
    ))
}
