import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch Usher playlist")
struct TwitchUsherPlaylistTests {

    @Test func masterURLIncludesTokenSigAndXtraStyleParams() throws {
        let token = TwitchPlaybackAccessToken(
            value: #"{"channel":"gotaga","expires":1}"#,
            signature: "abc123sig"
        )
        let url = try #require(TwitchUsherPlaylist.masterURL(login: "GoTaGa", token: token))
        #expect(url.host == "usher.ttvnw.net")
        #expect(url.path.hasSuffix("/gotaga.m3u8"))

        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let map = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(map["allow_source"] == "true")
        #expect(map["allow_audio_only"] == "true")
        #expect(map["fast_bread"] == "true")
        #expect(map["include_unavailable"] == "true")
        #expect(map["platform"] == "web")
        #expect(map["playlist_include_framerate"] == "true")
        #expect(map["supported_codecs"] == TwitchProxyConfig.supportedCodecsQueryValue)
        #expect(map["sig"] == "abc123sig")
        #expect(map["token"] == token.value)
        #expect(map["p"] != nil)
    }

    @Test func usherOfferFlagsMayContainAds() {
        let master = URL(string: "https://usher.ttvnw.net/api/v2/channel/hls/x.m3u8")!
        let offer = TwitchPlaybackOffer(
            masterURL: master,
            qualities: [],
            delivery: .usher,
            httpHeaders: TwitchUsherPlaylist.streamHeaders()
        )
        #expect(offer.mayContainAds)
        #expect(offer.delivery == .usher)
        #expect(offer.httpHeaders["Client-ID"] == TwitchConfig.gqlPlaybackClientID)
    }

    @Test func deviceIDPersists() {
        let suite = "twitch.deviceid.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = TwitchDeviceID.current(defaults: defaults)
        let second = TwitchDeviceID.current(defaults: defaults)
        #expect(first == second)
        #expect(first.count == 32)
    }
}
