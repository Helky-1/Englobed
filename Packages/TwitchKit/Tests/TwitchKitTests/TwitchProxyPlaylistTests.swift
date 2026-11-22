import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch proxy playlist config")
struct TwitchProxyPlaylistTests {

    @Test func liveURLIncludesXtraStyleQueryParams() throws {
        let url = try #require(TwitchProxyConfig.livePlaylistURL(
            base: "https://eu.luminous.dev/live",
            channel: "Example"
        ))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let map = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(url.path.hasSuffix("/example"))
        #expect(map["allow_source"] == "true")
        #expect(map["allow_audio_only"] == "true")
        #expect(map["fast_bread"] == "true")
        #expect(map["include_unavailable"] == "true")
        #expect(map["supported_codecs"] == TwitchProxyConfig.supportedCodecsQueryValue)
    }

    @Test func customTemplateKeepsExistingParamsAndFillsMissing() throws {
        let url = try #require(TwitchProxyConfig.expandCustomTemplate(
            "https://eu.luminous.dev/live/$channel?allow_source=true",
            channel: "forsen"
        ))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let map = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(url.absoluteString.contains("/forsen"))
        #expect(map["allow_source"] == "true")
        #expect(map["fast_bread"] == "true")
        #expect(map["supported_codecs"] == "av1,h265,h264")
    }

    @Test func rejectsUsherHosts() {
        let usher = URL(string: "https://usher.ttvnw.net/api/channel/hls/x.m3u8")!
        #expect(TwitchProxyConfig.isAllowedPlaylistMasterURL(usher) == false)
        #expect(TwitchProxyConfig.isTwitchAdBearingPlaylistHost("usher.ttvnw.net"))
        #expect(TwitchProxyConfig.isTwitchAdBearingPlaylistHost("euc12.playlist.ttvnw.net"))
    }

    @Test func detectsMasterPassthroughToTwitchCDN() {
        let master = URL(string: "https://eu.luminous.dev/live/gotaga")!
        let passthrough = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=8000000,RESOLUTION=1920x1080,FRAME-RATE=60
        https://euc12.playlist.ttvnw.net/v1/playlist/abc.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720,FRAME-RATE=60
        https://euc12.playlist.ttvnw.net/v1/playlist/def.m3u8
        """
        #expect(TwitchProxyConfig.masterPassesThroughTwitchCDN(body: passthrough, masterURL: master))

        let proxied = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=8000000,RESOLUTION=1920x1080,FRAME-RATE=60
        https://eu.luminous.dev/live/gotaga/1080p60/index-dvr.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720,FRAME-RATE=60
        relative/720p60/index-dvr.m3u8
        """
        #expect(TwitchProxyConfig.masterPassesThroughTwitchCDN(body: proxied, masterURL: master) == false)
    }

    @Test func pickBestPrefersHigherLadderThenStickyHost() throws {
        let low = ProxyPlaylistCandidate(
            url: URL(string: "https://eu.luminous.dev/live/a")!,
            body: "#EXTM3U",
            maxVideoHeight: 1080
        )
        let high = ProxyPlaylistCandidate(
            url: URL(string: "https://lb-eu.cdn-perfprod.com/live/a")!,
            body: "#EXTM3U",
            maxVideoHeight: 1440
        )
        let stickyLow = ProxyPlaylistCandidate(
            url: URL(string: "https://eu2.luminous.dev/live/a")!,
            body: "#EXTM3U",
            maxVideoHeight: 1080
        )

        let best = try #require(TwitchAdFreePlaylistResolver.pickBestCandidate(
            [low, high, stickyLow],
            preferredHost: "eu2.luminous.dev"
        ))
        #expect(best.url.host == "lb-eu.cdn-perfprod.com")
        #expect(best.maxVideoHeight == 1440)

        let tie = try #require(TwitchAdFreePlaylistResolver.pickBestCandidate(
            [low, stickyLow],
            preferredHost: "eu2.luminous.dev"
        ))
        #expect(tie.url.host == "eu2.luminous.dev")
    }

    @Test func failedHostCooldownSkipsBuiltinCandidates() {
        TwitchProxyConfig.resetFailedProxyHostsForTests()
        defer { TwitchProxyConfig.resetFailedProxyHostsForTests() }

        TwitchProxyConfig.markFailedProxyHost("eu.luminous.dev")
        let urls = TwitchProxyConfig.builtinCandidateURLs(for: "xqc")
        #expect(urls.contains { $0.host == "eu.luminous.dev" } == false)
        #expect(!urls.isEmpty)
    }
}

@Suite("Twitch 1440p offer")
struct Twitch1440OfferTests {
    private let master = URL(string: "https://eu.luminous.dev/live/example")!

    @Test func offerFlagsEnhancedBroadcastingAndMaxPicks1440() {
        let body = """
        #EXTM3U
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="chunked",NAME="1440p60 (source)",AUTOSELECT=YES,DEFAULT=YES
        #EXT-X-STREAM-INF:BANDWIDTH=8500000,RESOLUTION=2560x1440,CODECS="hvc1.1.6.L123.00,mp4a.40.2",VIDEO="chunked",FRAME-RATE=60.000
        https://video.example/chunked/index-dvr.m3u8
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="1080p60",NAME="1080p60",AUTOSELECT=YES,DEFAULT=YES
        #EXT-X-STREAM-INF:BANDWIDTH=6000000,RESOLUTION=1920x1080,CODECS="avc1.64002A,mp4a.40.2",VIDEO="1080p60",FRAME-RATE=60.000
        https://video.example/1080p60/index-dvr.m3u8
        """
        let qualities = TwitchHLSMasterParser.parse(body: body, masterURL: master)
        let offer = TwitchPlaybackOffer(masterURL: master, qualities: qualities)
        #expect(TwitchHLSMasterParser.maxVideoHeight(body: body, masterURL: master) == 1440)
        #expect(offer.has1440p)
        #expect(offer.maxVideoHeight == 1440)
        #expect(offer.bestVideoQuality?.height == 1440)

        let picked = TwitchQualityPreference.max.pick(from: offer)
        #expect(picked.url.absoluteString.contains("chunked"))
        #expect(picked.qualityID == "source" || picked.qualityID.contains("1440") || offer.bestVideoQuality?.id == picked.qualityID)
    }
}
