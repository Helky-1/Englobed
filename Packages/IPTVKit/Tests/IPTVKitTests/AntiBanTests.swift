import Foundation
import Testing
@testable import IPTVKit

/// Horloge mutable injectable dans les closures `@Sendable` (Swift 6).
private final class TestClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

@Test func cannotOpenSecondStreamWithoutClosing() {
    var barrier = IPTVConnectionBarrier(maxConnections: 1, releaseGrace: 0)
    // Call mutating open outside #expect — Swift Testing captures $0 as immutable.
    let first = barrier.open(trigger: .confirmedSelection)
    #expect(first)
    #expect(barrier.activeStreams == 1)
    // Sans close(), le plafond bloque (plus de reset abusif à 0).
    let second = barrier.open(trigger: .confirmedSelection)
    #expect(!second)
    #expect(barrier.activeStreams == 1)
    barrier.close()
    #expect(barrier.activeStreams == 0)
    let third = barrier.open(trigger: .confirmedSelection)
    #expect(third)
    #expect(barrier.activeStreams == 1)
}

@Test func maxConnectionsCeilingIsHonoured() {
    var barrier = IPTVConnectionBarrier(maxConnections: 2, releaseGrace: 0)
    // Call mutating open outside #expect — Swift Testing captures $0 as immutable.
    let first = barrier.open(trigger: .confirmedSelection)
    #expect(first)
    let second = barrier.open(trigger: .confirmedSelection)
    #expect(second)
    #expect(barrier.activeStreams == 2)
    let third = barrier.open(trigger: .confirmedSelection)
    #expect(!third)
    barrier.close()
    #expect(barrier.activeStreams == 1)
    let fourth = barrier.open(trigger: .confirmedSelection)
    #expect(fourth)
    #expect(barrier.activeStreams == 2)
}

@Test func focusOrHoverNeverOpensStream() {
    var barrier = IPTVConnectionBarrier(maxConnections: 1, releaseGrace: 0)
    let opened = barrier.open(trigger: .focusOrHover)
    #expect(!opened)
    #expect(barrier.activeStreams == 0)
}

@Test func releaseGraceDefaultsToOneSecond() {
    var now = Date(timeIntervalSince1970: 3_000)
    var barrier = IPTVConnectionBarrier(maxConnections: 1, now: { now })
    #expect(barrier.releaseGrace == 1)
    let opened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(opened)
    barrier.close(now: now)
    #expect(barrier.activeStreams == 0)
    #expect(barrier.heldSlots(now: now) == 1)
    let blocked = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(blocked == false)
    let until = barrier.secondsUntilAvailable(now: now)
    #expect(until == 1)
    now = now.addingTimeInterval(1)
    let ready = barrier.secondsUntilAvailable(now: now)
    #expect(ready == 0)
    let reopened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(reopened)
    #expect(barrier.activeStreams == 1)
}

@Test func closeIsIdempotentWhenNothingIsOpen() {
    let now = Date(timeIntervalSince1970: 4_000)
    var barrier = IPTVConnectionBarrier(maxConnections: 1, releaseGrace: 1, now: { now })
    barrier.close(now: now)
    #expect(barrier.activeStreams == 0)
    #expect(barrier.heldSlots(now: now) == 0)
    let opened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(opened)
    barrier.close(now: now)
    barrier.close(now: now)
    #expect(barrier.activeStreams == 0)
    #expect(barrier.heldSlots(now: now) == 1)
}

@Test func releaseGraceBlocksReuseUntilClockAdvances() {
    // 3 s est une grâce injectée (reprise « max connections »), pas le défaut (1 s).
    var now = Date(timeIntervalSince1970: 1_000)
    var barrier = IPTVConnectionBarrier(maxConnections: 1, releaseGrace: 3, now: { now })
    // Mutateurs hors `#expect` (Testing : `$0` immutable).
    let opened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(opened)
    barrier.close(now: now)
    #expect(barrier.activeStreams == 0)
    #expect(barrier.heldSlots(now: now) == 1)
    let blocked = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(blocked == false)
    let until = barrier.secondsUntilAvailable(now: now)
    #expect(until == 3)

    now = now.addingTimeInterval(2.5)
    let stillBlocked = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(stillBlocked == false)
    let remaining = barrier.secondsUntilAvailable(now: now)
    #expect(abs((remaining ?? -1) - 0.5) < 0.001)

    now = now.addingTimeInterval(0.5)
    let ready = barrier.secondsUntilAvailable(now: now)
    #expect(ready == 0)
    let reopened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(reopened)
    #expect(barrier.activeStreams == 1)
}

@Test func releaseGraceDoesNotExceedMaxConnections() {
    var now = Date(timeIntervalSince1970: 2_000)
    var barrier = IPTVConnectionBarrier(maxConnections: 1, releaseGrace: 5, now: { now })
    let opened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(opened)
    barrier.close(now: now)
    let blocked = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(blocked == false)
    // Un flux encore « tenu » en grâce : secondsUntilAvailable non nil.
    let held = barrier.secondsUntilAvailable(now: now)
    #expect(held != nil)
    // Sans grâce restante et sans close supplémentaire : nil seulement si openStreams saturent.
    now = now.addingTimeInterval(5)
    let reopened = barrier.open(trigger: .confirmedSelection, now: now)
    #expect(reopened)
    let saturated = barrier.secondsUntilAvailable(now: now)
    #expect(saturated == nil)
}

@Test func xtreamSessionCacheAvoidsReauth() {
    var cache = XtreamSessionCache(ttl: 60)
    #expect(!cache.isFresh)
    cache.markAuthenticated(base: URL(string: "http://example.com:8080")!)
    #expect(cache.isFresh)
    cache.invalidate()
    #expect(!cache.isFresh)
}

@Test func xmltvNegativeCacheBackoffGrowsAndForceBypasses() {
    var backoff = IPTVEPGRetryBackoff()
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    #expect(backoff.shouldSkip(now: start, force: false) == false)

    backoff.recordFailure(now: start)
    #expect(backoff.notBefore == start.addingTimeInterval(5 * 60))
    #expect(backoff.retryMinutesRemaining(now: start.addingTimeInterval(60)) == 4)
    #expect(backoff.shouldSkip(now: start.addingTimeInterval(60), force: false))
    #expect(backoff.shouldSkip(now: start.addingTimeInterval(60), force: true) == false)

    let secondAnchor = start.addingTimeInterval(5 * 60)
    backoff.recordFailure(now: secondAnchor)
    #expect(backoff.notBefore == secondAnchor.addingTimeInterval(10 * 60))

    backoff.recordSuccess()
    #expect(backoff.notBefore == nil)
    #expect(backoff.shouldSkip(now: start, force: false) == false)
    backoff.recordFailure(now: start)
    #expect(backoff.notBefore == start.addingTimeInterval(5 * 60))

    var capped = IPTVEPGRetryBackoff()
    var cursor = start
    var applied: TimeInterval = 0
    for _ in 0..<6 {
        let before = cursor
        capped.recordFailure(now: cursor)
        applied = capped.notBefore?.timeIntervalSince(before) ?? -1
        #expect(applied <= 30 * 60)
        cursor = capped.notBefore ?? cursor
    }
    #expect(applied == 30 * 60)
}

@Test func epgCacheSkipsFreshForegroundRefresh() {
    var policy = IPTVEPGCachePolicy(ttl: 30 * 60)
    policy.markedFetched(at: Date())
    #expect(!policy.shouldRefresh(force: false, foregroundResume: true))
    #expect(policy.shouldRefresh(force: true, foregroundResume: true))
}

@Test func epgSliceDiskCacheRoundTripAndFingerprint() {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-slice-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let cache = IPTVEPGSliceDiskCache(ttl: 60, fileName: "slice.json", directory: dir)
    let now = Date()
    let entries: [String: [IPTVEPGEntry]] = [
        "p1:1": [
            IPTVEPGEntry(
                id: "e1",
                channelId: "p1:1",
                title: "Now",
                start: now,
                end: now.addingTimeInterval(1800)
            ),
        ],
    ]
    let fp = IPTVEPGSliceDiskCache.fingerprint(
        providers: [("p1", IPTVCredentials(kind: .xtream, baseURL: "http://x", username: "u", password: "p"))]
    )
    cache.save(entries, fingerprint: fp)
    let loaded = cache.loadIfFresh(expectedFingerprint: fp)
    #expect(loaded?["p1:1"]?.first?.title == "Now")
    #expect(cache.loadIfFresh(expectedFingerprint: "other") == nil)

    let fp2 = IPTVEPGSliceDiskCache.fingerprint(
        providers: [("p1", IPTVCredentials(kind: .xtream, baseURL: "http://x", username: "u", password: "p"))]
    )
    #expect(fp == fp2)
}

@Test func epgDiskCacheRoundTripAndTTL() throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-epg-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let cache = IPTVEPGDiskCache(fingerprint: "abc123", ttl: 60, directory: dir)
    let payload = Data("<?xml version=\"1.0\"?><tv></tv>".utf8)
    cache.save(payload, fetchedAt: Date())
    let hit = try #require(cache.loadIfFresh())
    #expect(try Data(contentsOf: hit.fileURL) == payload)

    let stale = IPTVEPGDiskCache(fingerprint: "abc123", ttl: 0.001, directory: dir)
    // Re-save with old timestamp via meta by saving then waiting.
    stale.save(payload, fetchedAt: Date().addingTimeInterval(-10))
    #expect(stale.loadIfFresh() == nil)

    let creds = IPTVCredentials(kind: .xtream, baseURL: "http://x", username: "u", password: "secret")
    let fp = IPTVEPGDiskCache.fingerprint(for: creds)
    #expect(!fp.isEmpty)
    #expect(!fp.contains("secret"))
}

@Test func circuitBreakerRespectsRetryAfter() async {
    let clock = TestClock(Date(timeIntervalSince1970: 5_000))
    let breaker = IPTVCircuitBreaker(failureThreshold: 1, defaultCooldown: 60, now: { clock.now })
    await breaker.recordFailure(statusCode: 429, retryAfter: 0.2)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(0.25)
    #expect(await breaker.allowRequest() == true)
}

@Test func circuitBreakerTripsOnBanStatusesAndRearmsOnSuccess() async {
    let clock = TestClock(Date(timeIntervalSince1970: 6_000))
    let breaker = IPTVCircuitBreaker(failureThreshold: 5, defaultCooldown: 60, now: { clock.now })

    await breaker.recordFailure(statusCode: 403, retryAfter: 30)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(30)
    #expect(await breaker.allowRequest() == true)

    await breaker.recordFailure(statusCode: 509, retryAfter: 10)
    #expect(await breaker.allowRequest() == false)
    clock.now = clock.now.addingTimeInterval(10)
    #expect(await breaker.allowRequest() == true)

    await breaker.recordFailure(statusCode: nil, retryAfter: 15, forceOpen: true)
    #expect(await breaker.allowRequest() == false)
    await breaker.recordSuccess()
    #expect(await breaker.allowRequest() == true)
}

@Test func streamBanSignalClassifiesStatusesAndMaxConnections() {
    #expect(IPTVStreamBanSignal.classify(statusCode: 429)?.statusCode == 429)
    #expect(IPTVStreamBanSignal.classify(statusCode: 403)?.statusCode == 403)
    #expect(IPTVStreamBanSignal.classify(statusCode: 509)?.statusCode == 509)
    #expect(IPTVStreamBanSignal.classify(statusCode: 500) == nil)

    let maxConn = IPTVStreamBanSignal.classify(message: "Max connections reached")
    #expect(maxConn?.isMaxConnections == true)

    let fromText = IPTVStreamBanSignal.classify(message: "HTTP 429 Too Many Requests")
    #expect(fromText?.statusCode == 429)

    #expect(IPTVStreamBanSignal.classify(message: "startup timeout") == nil)
    #expect(IPTVStreamBanSignal.classify(message: "Live TV is busy") == nil)
}

@Test func playbackAndCatalogBreakersAreIndependent() async {
    let playback = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    let catalog = IPTVCircuitBreaker(failureThreshold: 3, defaultCooldown: 60)
    await catalog.recordFailure(statusCode: nil, retryAfter: nil)
    await catalog.recordFailure(statusCode: nil, retryAfter: nil)
    await catalog.recordFailure(statusCode: nil, retryAfter: nil)
    #expect(await catalog.allowRequest() == false)
    #expect(await playback.allowRequest() == true)
    await playback.recordFailure(statusCode: 429, retryAfter: 30)
    #expect(await playback.allowRequest() == false)
    #expect(await catalog.allowRequest() == false)
    await playback.recordSuccess()
    #expect(await playback.allowRequest() == true)
    #expect(await catalog.allowRequest() == false)
}

@Test func playbackLeaseReusesSlotAndEndIsIdempotent() {
    var lease = IPTVPlaybackLease()
    #expect(lease.begin(providerId: "a") == .needsOpen)
    #expect(lease.holdsSlot == false)
    let closedIdle = lease.end()
    #expect(closedIdle == nil)

    lease.didOpen(providerId: "a")
    #expect(lease.holdsSlot)
    #expect(lease.begin(providerId: "a") == .alreadyHeld)
    #expect(lease.begin(providerId: "b") == .needsOpen)
    let closed = lease.end()
    #expect(closed == "a")
    #expect(lease.holdsSlot == false)
    #expect(lease.end() == nil)
}

@Test func maxConnectionRetryWaitsThreeSecondsOnce() {
    #expect(IPTVMaxConnectionRetry.totalWait == 3)
    #expect(IPTVMaxConnectionRetry.allowsAnotherAttempt(previousAttempts: 0))
    #expect(IPTVMaxConnectionRetry.allowsAnotherAttempt(previousAttempts: 1) == false)
    #expect(IPTVMaxConnectionRetry.remainingWait(elapsedSinceRelease: 0) == 3)
    #expect(IPTVMaxConnectionRetry.remainingWait(elapsedSinceRelease: 1) == 2)
    #expect(IPTVMaxConnectionRetry.remainingWait(elapsedSinceRelease: 3) == 0)
    #expect(IPTVMaxConnectionRetry.remainingWait(elapsedSinceRelease: 5) == 0)
}

@Test func shortEPGGateDoesNotWaitOnXMLTVGate() async {
    let xmltv = IPTVEPGFetchGate(maxConcurrent: 1)
    let shortEPG = IPTVEPGFetchGate(maxConcurrent: 1)
    await xmltv.acquire()
    await shortEPG.acquire()
    await shortEPG.release()
    await xmltv.release()
}

@Test func zapDebounceKeepsOnlyLatestGeneration() {
    #expect(IPTVZapDebounce.shouldOpen(generation: 3, latest: 3))
    #expect(!IPTVZapDebounce.shouldOpen(generation: 2, latest: 3))
    #expect(IPTVZapDebounce.delay == 0.4)
}

@Test func epgGateCapsConcurrency() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 1)
    await gate.acquire()

    // Actor avoids Swift 6 "sending non-Sendable closure" on a shared `var`.
    actor Started {
        private(set) var value = false
        func mark() { value = true }
    }
    let started = Started()

    let task = Task {
        await gate.acquire()
        await started.mark()
        await gate.release()
    }
    try? await Task.sleep(for: .milliseconds(50))
    #expect(await started.value == false)
    await gate.release()
    await task.value
    #expect(await started.value)
}
