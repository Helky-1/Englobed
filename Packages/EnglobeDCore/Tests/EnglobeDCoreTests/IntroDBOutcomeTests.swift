import Foundation
import Testing
@testable import EnglobeDCore

private enum IntroDBOutcomeFixtures {
    static let segments = #"{"intro":{"start_sec":10,"end_sec":90},"outro":{"start_ms":1200000,"end_ms":1320000}}"#
    static let empty = "{}"
    static let malformed = #"{"intro":{"start_sec":"invalid","end_sec":90}}"#
}

private final class OutcomeClock: @unchecked Sendable {
    var now: Date

    init(_ now: Date) {
        self.now = now
    }
}

private actor CancellationHTTP: IntroDBHTTPPerforming {
    private var didStart = false
    private var startContinuation: CheckedContinuation<Void, Never>?

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        didStart = true
        startContinuation?.resume()
        startContinuation = nil
        try await Task.sleep(for: .seconds(60))
        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: 200,
                  httpVersion: "HTTP/1.1",
                  headerFields: nil
              )
        else {
            throw URLError(.badServerResponse)
        }
        return (Data(IntroDBOutcomeFixtures.segments.utf8), response)
    }

    func waitForStart() async {
        guard !didStart else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            startContinuation = continuation
        }
    }
}

private func makeOutcomeClient(
    http: any IntroDBHTTPPerforming,
    clock: @escaping @Sendable () -> Date = { Date() }
) -> (client: IntroDBClient, cache: IntroDBCache, directory: URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("introdb-outcome-\(UUID().uuidString)", isDirectory: true)
    let cache = IntroDBCache(directory: directory, clock: clock)
    let client = IntroDBClient(http: http, cache: cache, clock: clock)
    return (client, cache, directory)
}

@Test func validSegmentsAreReturnedAndCachedPositively() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue(status: 200, json: IntroDBOutcomeFixtures.segments)
    let (client, cache, directory) = makeOutcomeClient(http: mock)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    let first = try await client.fetch(query)
    #expect(first.segments.count == 2)
    #expect(first.source == .network)
    #expect(cache.get(query.cacheKey)?.segments.count == 2)

    let second = try await client.fetch(query)
    #expect(second.segments.count == 2)
    #expect(second.source == .memoryCache)
    #expect(mock.requestCount == 1)

    let stats = await client.stats()
    #expect(stats.networkOK == 1)
    #expect(stats.cacheHits == 1)
    #expect(stats.emptyResponses == 0)
    #expect(stats.decodingErrors == 0)
    try? FileManager.default.removeItem(at: directory)
}

@Test func validEmptyResponseUsesNegativeCacheUntilExpiration() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue(status: 200, json: IntroDBOutcomeFixtures.empty)
    mock.enqueue(status: 200, json: IntroDBOutcomeFixtures.segments)
    let clock = OutcomeClock(Date(timeIntervalSince1970: 1_700_000_000))
    let (client, cache, directory) = makeOutcomeClient(http: mock, clock: { clock.now })
    let query = IntroDBQuery(imdbID: "tt0000001", isMovie: true)

    let first = try await client.fetch(query)
    #expect(first.segments.isEmpty)
    #expect(first.source == .network)
    #expect(cache.get(query.cacheKey)?.segments.isEmpty == true)

    let cached = try await client.fetch(query)
    #expect(cached.segments.isEmpty)
    #expect(cached.source == .memoryCache)
    #expect(mock.requestCount == 1)

    clock.now = clock.now.addingTimeInterval(25 * 60 * 60)
    let refreshed = try await client.fetch(query)
    #expect(refreshed.segments.count == 2)
    #expect(refreshed.source == .network)
    #expect(mock.requestCount == 2)

    let stats = await client.stats()
    #expect(stats.emptyResponses == 1)
    #expect(stats.cacheHits == 1)
    #expect(stats.cacheMisses == 2)
    #expect(stats.networkOK == 1)
    try? FileManager.default.removeItem(at: directory)
}

@Test func malformedJSONThrowsAndDoesNotPoisonNextRequest() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue(status: 200, json: IntroDBOutcomeFixtures.malformed)
    mock.enqueue(status: 200, json: IntroDBOutcomeFixtures.segments)
    let (client, cache, directory) = makeOutcomeClient(http: mock)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    await #expect(throws: IntroDBFetchError.decoding) {
        _ = try await client.fetch(query)
    }
    #expect(cache.get(query.cacheKey) == nil)

    let failureStats = await client.stats()
    #expect(failureStats.errors == 1)
    #expect(failureStats.decodingErrors == 1)
    #expect(failureStats.emptyResponses == 0)

    let retry = try await client.fetch(query)
    #expect(retry.segments.count == 2)
    #expect(mock.requestCount == 2)
    try? FileManager.default.removeItem(at: directory)
}

@Test func emptyHTTPBodyIsNotAValidEmptyResponse() async {
    let mock = IntroDBMockHTTP()
    mock.enqueue(status: 200, json: "")
    let (client, cache, directory) = makeOutcomeClient(http: mock)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    await #expect(throws: IntroDBFetchError.decoding) {
        _ = try await client.fetch(query)
    }
    #expect(cache.get(query.cacheKey) == nil)

    let stats = await client.stats()
    #expect(stats.errors == 1)
    #expect(stats.decodingErrors == 1)
    #expect(stats.emptyResponses == 0)
    try? FileManager.default.removeItem(at: directory)
}

@Test func networkErrorThrowsAndDoesNotCache() async throws {
    let mock = IntroDBMockHTTP()
    mock.enqueue { _ in
        IntroDBMockHTTP.Response(error: URLError(.cannotFindHost))
    }
    let (client, cache, directory) = makeOutcomeClient(http: mock)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    await #expect(throws: IntroDBFetchError.network) {
        _ = try await client.fetch(query)
    }
    #expect(cache.get(query.cacheKey) == nil)

    let failureStats = await client.stats()
    #expect(failureStats.errors == 1)
    #expect(failureStats.decodingErrors == 0)
    #expect(failureStats.emptyResponses == 0)

    mock.enqueue(status: 200, json: IntroDBOutcomeFixtures.segments)
    let retry = try await client.fetch(query)
    #expect(retry.segments.count == 2)
    #expect(mock.requestCount == 2)
    try? FileManager.default.removeItem(at: directory)
}

@Test func cancellationThrowsAndDoesNotCache() async {
    let http = CancellationHTTP()
    let (client, cache, directory) = makeOutcomeClient(http: http)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)
    let task = Task<IntroDBClient.FetchOutcome, Error> {
        try await client.fetch(query)
    }

    await http.waitForStart()
    await client.cancelInFlight()
    await #expect(throws: IntroDBFetchError.cancelled) {
        _ = try await task.value
    }
    #expect(cache.get(query.cacheKey) == nil)

    let stats = await client.stats()
    #expect(stats.errors == 0)
    #expect(stats.decodingErrors == 0)
    #expect(stats.emptyResponses == 0)
    try? FileManager.default.removeItem(at: directory)
}

@Test func urlCancellationIsNotCountedAsNetworkError() async {
    let mock = IntroDBMockHTTP()
    mock.enqueue { _ in
        IntroDBMockHTTP.Response(error: URLError(.cancelled))
    }
    let (client, cache, directory) = makeOutcomeClient(http: mock)
    let query = IntroDBQuery(imdbID: "tt0137523", isMovie: true)

    await #expect(throws: IntroDBFetchError.cancelled) {
        _ = try await client.fetch(query)
    }
    #expect(cache.get(query.cacheKey) == nil)

    let stats = await client.stats()
    #expect(stats.errors == 0)
    #expect(stats.emptyResponses == 0)
    try? FileManager.default.removeItem(at: directory)
}
