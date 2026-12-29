import Foundation
import Testing
@testable import EnglobeDCore

private final class TestClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

@Test func cachePositiveAndNegativeTTL() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-ttl-\(UUID().uuidString)", isDirectory: true)
    let clock = TestClock(Date(timeIntervalSince1970: 1_700_000_000))
    let cache = IntroDBCache(directory: dir, clock: { clock.now })

    cache.put("tt1", segments: [IntroDBSegment(type: "Intro", start: 1, end: 10)], isEmpty: false, now: clock.now)
    cache.put("tt2", segments: [], isEmpty: true, now: clock.now)

    #expect(cache.get("tt1", now: clock.now)?.segments.count == 1)
    #expect(cache.get("tt2", now: clock.now)?.segments.isEmpty == true)

    // 25 h : négatif expiré, positif encore frais.
    clock.now = clock.now.addingTimeInterval(25 * 60 * 60)
    #expect(cache.get("tt2", now: clock.now) == nil)
    #expect(cache.get("tt1", now: clock.now)?.segments.count == 1)

    // 8 jours : positif expiré.
    clock.now = clock.now.addingTimeInterval(7 * 24 * 60 * 60)
    #expect(cache.get("tt1", now: clock.now) == nil)

    try? FileManager.default.removeItem(at: dir)
}

@Test func cacheLRUEviction() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-lru-\(UUID().uuidString)", isDirectory: true)
    let clock = TestClock(Date(timeIntervalSince1970: 1_700_000_000))
    // ~100 o / entrée : 250 force une eviction dès le 4ᵉ put.
    let cache = IntroDBCache(directory: dir, maxDiskBytes: 250, clock: { clock.now })

    let big = [IntroDBSegment(type: "Intro", start: 0, end: 90)]
    cache.put("a", segments: big, isEmpty: false, now: clock.now)
    clock.now = clock.now.addingTimeInterval(1)
    cache.put("b", segments: big, isEmpty: false, now: clock.now)
    clock.now = clock.now.addingTimeInterval(1)
    cache.put("c", segments: big, isEmpty: false, now: clock.now)

    // Accès récent à `c` ; `a` (plus vieux) devrait partir si dépassement.
    _ = cache.get("c", now: clock.now)
    clock.now = clock.now.addingTimeInterval(1)
    cache.put("d", segments: big, isEmpty: false, now: clock.now)

    let remaining = ["a", "b", "c", "d"].filter { cache.get($0, now: clock.now) != nil }
    #expect(remaining.count < 4)
    #expect(!remaining.contains("a"))
    try? FileManager.default.removeItem(at: dir)
}

@Test func fetchDedupesInFlightRequests() async throws {
    let mock = IntroDBMockHTTP()
    mock.artificialDelayMs = 80
    mock.enqueue { _ in
        IntroDBMockHTTP.Response(
            status: 200,
            data: Data(#"{"intro":{"start_sec":10,"end_sec":90}}"#.utf8)
        )
    }
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-dedup-\(UUID().uuidString)", isDirectory: true)
    let cache = IntroDBCache(directory: dir)
    let client = IntroDBClient(http: mock, cache: cache)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    async let a = client.fetch(query)
    async let b = client.fetch(query)
    let (ra, rb) = try await (a, b)
    #expect(ra.segments.count == 1)
    #expect(rb.segments.count == 1)
    #expect(mock.requestCount == 1)
    try? FileManager.default.removeItem(at: dir)
}

@Test func errorsAreNotCached() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue(status: 500, json: "oops")
    mock.enqueue(status: 500, json: "oops")
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-err-\(UUID().uuidString)", isDirectory: true)
    let cache = IntroDBCache(directory: dir)
    let client = IntroDBClient(http: mock, cache: cache)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    await #expect(throws: IntroDBFetchError.http(status: 500)) {
        _ = try await client.fetch(query)
    }
    #expect(cache.get(query.cacheKey) == nil)

    mock.enqueue(status: 200, json: #"{"intro":{"start_sec":1,"end_sec":10}}"#)
    let second = try await client.fetch(query)
    #expect(second.segments.count == 1)
    #expect(mock.requestCount == 3)
    try? FileManager.default.removeItem(at: dir)
}

@Test func http404IsNotCachedNegatively() async {
    let mock = IntroDBMockHTTP()
    mock.enqueue(status: 404, json: "")
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-404-\(UUID().uuidString)", isDirectory: true)
    let cache = IntroDBCache(directory: dir)
    let client = IntroDBClient(http: mock, cache: cache)
    let query = IntroDBQuery(imdbID: "tt0000001", isMovie: true)

    await #expect(throws: IntroDBFetchError.http(status: 404)) {
        _ = try await client.fetch(query)
    }
    #expect(mock.requestCount == 1)
    #expect(cache.get(query.cacheKey) == nil)

    let stats = await client.stats()
    #expect(stats.errors == 1)
    #expect(stats.emptyResponses == 0)
    #expect(stats.cacheHits == 0)
    try? FileManager.default.removeItem(at: dir)
}

@Test func retryAfterSetsGlobalCooldown() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue { _ in
        IntroDBMockHTTP.Response(status: 429, data: Data(), headers: ["Retry-After": "2"])
    }
    mock.enqueue(status: 200, json: #"{"intro":{"start_sec":1,"end_sec":10}}"#)

    let clock = TestClock(Date(timeIntervalSince1970: 1_700_000_000))
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-429-\(UUID().uuidString)", isDirectory: true)
    let cache = IntroDBCache(directory: dir, clock: { clock.now })
    let client = IntroDBClient(http: mock, cache: cache, clock: { clock.now })
    await client.setClock { clock.now }

    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)
    await #expect(throws: IntroDBFetchError.http(status: 429)) {
        _ = try await client.fetch(query)
    }
    #expect(await client.isCoolingDown)

    await #expect(throws: IntroDBFetchError.coolingDown) {
        _ = try await client.fetch(query)
    }
    #expect(mock.requestCount == 1)

    clock.now = clock.now.addingTimeInterval(3)
    let after = try await client.fetch(query)
    #expect(after.segments.count == 1)
    #expect(mock.requestCount == 2)

    let stats = await client.stats()
    #expect(stats.rateLimited429 == 1)
    try? FileManager.default.removeItem(at: dir)
}

@Test func retryOnceOnTimeoutThenSucceeds() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue { _ in
        IntroDBMockHTTP.Response(error: URLError(.timedOut))
    }
    mock.enqueue(status: 200, json: #"{"intro":{"start_sec":5,"end_sec":40}}"#)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("introdb-retry-\(UUID().uuidString)", isDirectory: true)
    let cache = IntroDBCache(directory: dir)
    let client = IntroDBClient(http: mock, cache: cache)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)
    let outcome = try await client.fetch(query)
    #expect(outcome.segments.count == 1)
    #expect(mock.requestCount == 2)
    try? FileManager.default.removeItem(at: dir)
}
