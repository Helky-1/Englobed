import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeMusicKit

// MARK: - Tests LrcLib (HTTP mocké, sans réseau)

@Test func parsesSyncedLRC() {
    let lrc = """
    [ar:Daft Punk]
    [ti:Get Lucky]
    [00:12.50]We're up all night
    [00:15.00]To get lucky
    [00:18.25][00:20.00]Repeat line with two stamps
    """

    let lines = LrcLibClient.parseLRC(lrc)

    // Les balises de métadonnée sont ignorées ; la ligne à deux timestamps
    // produit deux entrées.
    #expect(lines.count == 4)
    #expect(lines[0].startSeconds == 12.5)
    #expect(lines[0].text == "We're up all night")
    #expect(lines[1].startSeconds == 15.0)
    #expect(lines[2].startSeconds == 18.25)
    #expect(lines[2].text == "Repeat line with two stamps")
    #expect(lines[3].startSeconds == 20.0)
    #expect(lines[3].text == "Repeat line with two stamps")
}

@Test func normalizesLRCFractions() {
    // .5 = 500 ms, .05 = 50 ms, .005 = 5 ms.
    let lines = LrcLibClient.parseLRC("[00:01.5]A\n[00:02.05]B\n[00:03.005]C")
    #expect(lines.count == 3)
    #expect(lines[0].startSeconds == 1.5)
    #expect(lines[1].startSeconds == 2.05)
    #expect(lines[2].startSeconds == 3.005)
}

@Test func fetchesSyncedLyrics() async throws {
    let payload = #"{"syncedLyrics": "[00:12.50]We're up all night\n[00:15.00]To get lucky", "plainLyrics": "ignored"}"#
    let http = MockHTTP([.json(jsonString(payload))])
    let client = LrcLibClient(http: http)

    let lyrics = try await client.lyrics(
        track: "Get Lucky",
        artist: "Daft Punk",
        album: "Random Access Memories",
        durationSeconds: 248
    )

    #expect(lyrics?.source == "lrclib")
    #expect(lyrics?.isSynced == true)
    #expect(lyrics?.lines.count == 2)
    #expect(lyrics?.lines[0].text == "We're up all night")

    // Requête : paramètres track/artist/album/duration.
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    let url = requests[0].url?.absoluteString ?? ""
    #expect(url.hasPrefix("https://lrclib.net/api/get?"))
    #expect(url.contains("track_name=Get%20Lucky") || url.contains("track_name=Get+Lucky"))
    #expect(url.contains("artist_name=Daft%20Punk") || url.contains("artist_name=Daft+Punk"))
    #expect(url.contains("album_name=Random%20Access%20Memories") || url.contains("album_name=Random+Access+Memories"))
    #expect(url.contains("duration=248"))
}

@Test func returnsNilOn404() async throws {
    let http = MockHTTP([.json(Data(), status: 404)])
    let client = LrcLibClient(http: http)

    let lyrics = try await client.lyrics(track: "Unknown", artist: "Nobody")
    #expect(lyrics == nil)
}

@Test func fallsBackToPlainLyrics() async throws {
    let payload = #"{"plainLyrics": "Line one\nLine two"}"#
    let http = MockHTTP([.json(jsonString(payload))])
    let client = LrcLibClient(http: http)

    let lyrics = try await client.lyrics(track: "T", artist: "A")

    #expect(lyrics?.isSynced == false)
    #expect(lyrics?.lines.count == 2)
    #expect(lyrics?.lines[0].startSeconds == nil)
    #expect(lyrics?.lines[1].text == "Line two")
}

@Test func mapsLrcLibHTTPFailure() async {
    let http = MockHTTP([.json(Data(), status: 500)])
    let client = LrcLibClient(http: http)

    do {
        _ = try await client.lyrics(track: "T", artist: "A")
        Issue.record("Expected failure")
    } catch {
        #expect(error as? MusicError == .httpStatus(500))
    }
}
