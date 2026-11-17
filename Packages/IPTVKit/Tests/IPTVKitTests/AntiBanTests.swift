import Foundation
import Testing
@testable import IPTVKit

@Test func cannotOpenSecondStreamWithoutClosing() {
    var barrier = IPTVConnectionBarrier(maxConnections: 1)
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
    var barrier = IPTVConnectionBarrier(maxConnections: 2)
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
    var barrier = IPTVConnectionBarrier(maxConnections: 1)
    let opened = barrier.open(trigger: .focusOrHover)
    #expect(!opened)
    #expect(barrier.activeStreams == 0)
}

@Test func xtreamSessionCacheAvoidsReauth() {
    var cache = XtreamSessionCache(ttl: 60)
    #expect(!cache.isFresh)
    cache.markAuthenticated(base: URL(string: "http://example.com:8080")!)
    #expect(cache.isFresh)
    cache.invalidate()
    #expect(!cache.isFresh)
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
    let hit = cache.loadIfFresh()
    #expect(hit?.data == payload)
    #expect(hit != nil)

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
    let breaker = IPTVCircuitBreaker(failureThreshold: 1, defaultCooldown: 0.2)
    await breaker.recordFailure(statusCode: 429, retryAfter: 0.2)
    #expect(await breaker.allowRequest() == false)
    try? await Task.sleep(for: .milliseconds(250))
    #expect(await breaker.allowRequest() == true)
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
