import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch ad media playlist")
struct TwitchAdPlaylistTests {

    @Test func clearLiveHasNoAds() {
        let body = """
        #EXTM3U
        #EXT-X-VERSION:6
        #EXT-X-TARGETDURATION:6
        #EXT-X-DATERANGE:ID="playlist-session-1",CLASS="twitch-session",START-DATE="2026-01-01T00:00:00.000Z",END-ON-NEXT=YES
        #EXTINF:2.000,live
        https://cdn.example/1.ts
        #EXTINF:2.000,live
        https://cdn.example/2.ts
        """
        let result = TwitchAdPlaylistParser.probe(body: body)
        #expect(result.isPlayingAd == false)
        #expect(result.rollType == nil)
    }

    @Test func detectsAdTitleAndRollTypeFromDateRange() {
        let body = """
        #EXTM3U
        #EXT-X-VERSION:6
        #EXT-X-DATERANGE:ID="stitched-ad-1",CLASS="twitch-stitched-ad",START-DATE="2026-01-01T00:00:00.000Z",DURATION=30.0,X-TV-TWITCH-AD-ROLL-TYPE="MIDROLL"
        #EXTINF:2.000,live
        https://cdn.example/1.ts
        #EXTINF:2.000,Amazon
        https://cdn.example/ad.ts
        """
        let result = TwitchAdPlaylistParser.probe(body: body)
        #expect(result.isPlayingAd)
        #expect(result.rollType == "midroll")
    }

    @Test func liveAfterAdClearsBlocking() {
        let body = """
        #EXTM3U
        #EXT-X-DATERANGE:ID="stitched-ad-1",CLASS="twitch-stitched-ad",START-DATE="2026-01-01T00:00:00.000Z",X-TV-TWITCH-AD-ROLL-TYPE="MIDROLL"
        #EXTINF:2.000,Amazon
        https://cdn.example/ad.ts
        #EXTINF:2.000,live
        https://cdn.example/2.ts
        """
        #expect(TwitchAdPlaylistParser.probe(body: body).isPlayingAd == false)
    }

    @Test func detectsAdTitleAlone() {
        let body = """
        #EXTM3U
        #EXTINF:2.000,Adform|foo
        https://cdn.example/ad.ts
        """
        #expect(TwitchAdPlaylistParser.probe(body: body).isPlayingAd)
    }

    @Test func prerollRollType() {
        let body = """
        #EXTM3U
        #EXT-X-DATERANGE:ID="stitched-ad-pre",CLASS="twitch-stitched-ad",START-DATE="2026-01-01T00:00:00.000Z",X-TV-TWITCH-AD-ROLL-TYPE="PREROLL"
        #EXTINF:2.000,DCM
        https://cdn.example/ad.ts
        """
        let result = TwitchAdPlaylistParser.probe(body: body)
        #expect(result.isPlayingAd)
        #expect(result.rollType == "preroll")
    }

    @Test func rollTypeNilWithoutDateRange() {
        let body = """
        #EXTM3U
        #EXTINF:2.000,Amazon
        https://cdn.example/ad.ts
        """
        let result = TwitchAdPlaylistParser.probe(body: body)
        #expect(result.isPlayingAd)
        #expect(result.rollType == nil)
    }
}
