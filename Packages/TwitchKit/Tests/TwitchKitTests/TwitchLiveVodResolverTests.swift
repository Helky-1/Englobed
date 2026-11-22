import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch live VOD delay paths")
struct TwitchLiveVodResolverTests {

    @Test func pathHashMatchesXtraStyleSlug() {
        let slug = TwitchLiveVodResolver.pathSlug(
            login: "gotaga",
            streamID: "318381952866",
            createdAtSeconds: 1_700_000_000
        )
        #expect(slug == "gotaga_318381952866_1700000000")
        let hash = TwitchLiveVodResolver.pathHashPrefix(slug)
        #expect(hash.count == 20)
        #expect(hash == TwitchLiveVodResolver.pathHashPrefix(slug))
    }

    @Test func baseDirectoryJoinsHashAndSlug() throws {
        let url = try #require(TwitchLiveVodResolver.baseDirectoryURL(
            domain: "https://vod-secure.twitch.tv",
            login: "gotaga",
            streamID: "1",
            createdAtSeconds: 100
        ))
        #expect(url.host == "vod-secure.twitch.tv")
        #expect(url.path.contains("gotaga_1_100"))
        let hash = TwitchLiveVodResolver.pathHashPrefix("gotaga_1_100")
        #expect(url.path.contains(hash))
    }

    @Test func parseVodDurationPrefersTwitchTotalSecs() {
        let body = """
        #EXTM3U
        #EXT-X-TWITCH-TOTAL-SECS:120.5
        #EXTINF:2.000,live
        https://cdn.example/1.ts
        #EXTINF:2.000,live
        https://cdn.example/2.ts
        """
        #expect(TwitchLiveVodResolver.parseVodDurationSeconds(body) == 120.5)
    }

    @Test func parseVodDurationFallsBackToExtinfSum() {
        let body = """
        #EXTM3U
        #EXTINF:10.0,live
        https://cdn.example/1.ts
        #EXTINF:5.5,live
        https://cdn.example/2.ts
        """
        #expect(TwitchLiveVodResolver.parseVodDurationSeconds(body) == 15.5)
    }

    @Test func vodDelayOfferDoesNotFlagAds() {
        let master = URL(string: "file:///tmp/master.m3u8")!
        let offer = TwitchPlaybackOffer(
            masterURL: master,
            qualities: [],
            delivery: .vodDelay,
            httpHeaders: [:]
        )
        #expect(offer.mayContainAds == false)
        #expect(offer.vodDelayOffsetSeconds == TwitchLiveVodResolver.targetOffsetSeconds)
        #expect(offer.delivery == .vodDelay)
    }
}
