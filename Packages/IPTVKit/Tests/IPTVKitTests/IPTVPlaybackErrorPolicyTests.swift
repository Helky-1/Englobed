import Foundation
import Testing
@testable import IPTVKit

private struct PolicyMessageError: Error, LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private struct PolicyCancellationError: Error {}

// MARK: - IPTVError path (owner-based playback)

@Test func playbackHTTPBanStatusTripsBreakerWhenCurrent() {
    for code in [403, 429, 509] {
        let event = IPTVPlaybackErrorPolicy.breakerEvent(
            for: IPTVError.httpStatus(code),
            isCurrent: true,
            isCancelled: false
        )
        #expect(event == .failure(statusCode: code, retryAfter: nil, forceOpen: true))
    }
}

@Test func playbackNonBanHTTPStatusDoesNotTripBreaker() {
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: IPTVError.httpStatus(500),
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == nil)
}

@Test func playbackBanStatusIgnoredWhenStale() {
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: IPTVError.httpStatus(403),
        isCurrent: false,
        isCancelled: false
    )
    #expect(event == nil)
}

@Test func playbackBanStatusIgnoredWhenCancelled() {
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: IPTVError.httpStatus(429),
        isCurrent: true,
        isCancelled: true
    )
    #expect(event == nil)
}

@Test func playbackNonHTTPIPTVErrorDoesNotTripBreaker() {
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: IPTVError.incompleteCredentials,
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == nil)
}

// MARK: - Generic Error path (owner-based playback)

@Test func playbackCancellationErrorNeverTripsBreaker() {
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: CancellationError(),
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == nil)
}

@Test func playbackGenericCancellationErrorNeverTripsBreaker() {
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: PolicyCancellationError(),
        isCurrent: true,
        isCancelled: true
    )
    #expect(event == nil)
}

@Test func playbackMaxConnectionsMessageTripsBreaker() {
    let error = PolicyMessageError(message: "Max connections reached")
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: error,
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == .failure(statusCode: nil, retryAfter: nil, forceOpen: true))
}

@Test func playbackHTTPStatusInMessageTripsBreaker() {
    let error = PolicyMessageError(message: "HTTP 429 Too Many Requests")
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: error,
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == .failure(statusCode: 429, retryAfter: nil, forceOpen: true))
}

@Test func playbackTransientErrorDoesNotTripBreaker() {
    let error = PolicyMessageError(message: "Temporary network failure")
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: error,
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == nil)
}

@Test func playbackGenericErrorIgnoredWhenStale() {
    let error = PolicyMessageError(message: "Max connections reached")
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: error,
        isCurrent: false,
        isCancelled: false
    )
    #expect(event == nil)
}

@Test func playbackGenericErrorIgnoredWhenCancelled() {
    let error = PolicyMessageError(message: "HTTP 403 Forbidden")
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: error,
        isCurrent: true,
        isCancelled: true
    )
    #expect(event == nil)
}

// MARK: - Breaker integration: cancellation error leaves breaker closed

@Test func cancellationErrorLeavesBreakerUnaffected() async {
    let breaker = IPTVCircuitBreaker(failureThreshold: 1, defaultCooldown: 60)
    let event = IPTVPlaybackErrorPolicy.breakerEvent(
        for: CancellationError(),
        isCurrent: true,
        isCancelled: false
    )
    #expect(event == nil)
    if let event {
        let sequence = breaker.reserveEvent()
        await breaker.record(sequencedEvent: event, sequence: sequence)
    }
    #expect(await breaker.allowRequest() == true)
}
