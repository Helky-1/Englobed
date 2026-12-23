import Foundation
import Testing
@testable import YouTubeMusicKit

private final class LockedClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ value: Date) {
        self.value = value
    }

    func date() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance(_ seconds: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        value = value.addingTimeInterval(seconds)
    }
}

private let cacheTestLyrics = MusicLyrics(
    lines: [LyricLine(startSeconds: 1, text: "One")],
    source: "lrclib"
)

@Test func cacheNormalizesKeysAndExpiresEntries() async {
    let clock = LockedClock(Date(timeIntervalSince1970: 1_000))
    let cache = LrcLibLyricCache(ttl: 60, now: clock.date)
    let storedKey = LrcLibCacheKey(track: " Get   Lucky ", artist: "Daft Punk", album: " RAM ", durationSeconds: 248)
    let readKey = LrcLibCacheKey(track: "get lucky", artist: "daft punk", album: "ram", durationSeconds: 248)

    await cache.store(cacheTestLyrics, for: storedKey)
    let cached = await cache.lyrics(for: readKey)
    #expect(cached == cacheTestLyrics)

    clock.advance(61)
    let expired = await cache.lyrics(for: readKey)
    #expect(expired == nil)
}

@Test func cacheEvictsTheOldestEntryAtCapacity() async {
    let clock = LockedClock(Date(timeIntervalSince1970: 1_000))
    let cache = LrcLibLyricCache(now: clock.date)
    for index in 0..<LrcLibLyricCache.maximumEntries {
        await cache.store(cacheTestLyrics, for: LrcLibCacheKey(track: "Song \(index)", artist: "Artist"))
        clock.advance(1)
    }
    await cache.store(cacheTestLyrics, for: LrcLibCacheKey(track: "New song", artist: "Artist"))

    let evicted = await cache.lyrics(for: LrcLibCacheKey(track: "Song 0", artist: "Artist"))
    let newest = await cache.lyrics(for: LrcLibCacheKey(track: "New song", artist: "Artist"))
    #expect(evicted == nil)
    #expect(newest == cacheTestLyrics)
}

@Test func exactLyricsCacheHitAvoidsASecondHTTPRequest() async throws {
    let clock = LockedClock(Date(timeIntervalSince1970: 1_000))
    let cache = LrcLibLyricCache(now: clock.date)
    let payload = #"{"syncedLyrics":"[00:01.00]One"}"#
    let http = MockHTTP([.json(jsonString(payload))])
    let client = LrcLibClient(http: http, cache: cache)

    let first = try await client.lyrics(track: " Get  Lucky ", artist: "Daft Punk")
    let second = try await client.lyrics(track: "get lucky", artist: "daft punk")

    #expect(first == second)
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
}

@Test func lyricsSearchParsesCandidatesAndClampsLimit() async throws {
    let payload = #"[{"id":42,"track_name":"Get Lucky","artist_name":"Daft Punk","album_name":"RAM","duration":248,"syncedLyrics":"[00:01.00]One"}]"#
    let http = MockHTTP([.json(jsonString(payload))])
    let client = LrcLibClient(http: http)

    let results = try await client.search(track: "Get Lucky", artist: "Daft Punk", limit: 50)

    #expect(results.count == 1)
    #expect(results[0].id == 42)
    #expect(results[0].trackName == "Get Lucky")
    #expect(results[0].durationSeconds == 248)
    #expect(results[0].lyrics.isSynced)
    let requests = await http.recordedRequests()
    #expect(requests[0].url?.absoluteString.contains("/search?") == true)
    #expect(requests[0].url?.absoluteString.contains("limit=20") == true)
}

@Test func lrcLibResponseSizeIsBounded() async {
    let payload = #"{"plainLyrics":"This response is too large"}"#
    let http = MockHTTP([.json(jsonString(payload))])
    let client = LrcLibClient(http: http, maximumResponseBytes: 8)

    await #expect(throws: MusicError.invalidResponse) {
        _ = try await client.lyrics(track: "T", artist: "A")
    }
}

@Test func lyricsOffsetIsBoundedAndDoesNotAccumulate() {
    let lyrics = MusicLyrics(
        lines: [
            LyricLine(startSeconds: 1, text: "One"),
            LyricLine(startSeconds: 5, text: "Five"),
        ],
        source: "lrclib"
    )

    let adjusted = lyrics.adjusted(offset: -2)
    #expect(adjusted.lines.map(\.startSeconds) == [0, 3])
    #expect(lyrics.adjusted(offset: 500).lines.map(\.startSeconds) == [121, 125])
    #expect(lyrics.adjusted(offset: .nan).lines.map(\.startSeconds) == [1, 5])
    #expect(MusicLyricsOffsetPolicy.clamped(-500) == -120)
}
