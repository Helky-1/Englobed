import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch stream resolver proxy only")
struct TwitchStreamResolverTests {
    @Test func customProxySuccessPreservesResolutionAndLegacyModes() async throws {
        let template = "https://proxy.example/live/$channel?fast_bread=true"
        let masterURL = try #require(URL(string: "https://proxy.example/live/gotaga/master.m3u8"))
        let body = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=6000000,RESOLUTION=1920x1080
        https://proxy.example/live/gotaga/1080p/index.m3u8
        """
        let master = TwitchResolvedMaster(
            url: masterURL,
            playlistBody: body,
            maxVideoHeight: 1080
        )
        let resolver = TwitchStreamResolver(customTemplate: template) { channel, receivedTemplate in
            #expect(channel == "gotaga")
            #expect(receivedTemplate == template)
            return master
        }
        let defaults = UserDefaults.standard
        let hostKey = TwitchProxyConfig.lastValidProxyHostKey
        let previousHost = defaults.string(forKey: hostKey)
        defer {
            if let previousHost {
                defaults.set(previousHost, forKey: hostKey)
            } else {
                defaults.removeObject(forKey: hostKey)
            }
        }

        for mode in TwitchAdProtectionMode.allCases {
            let offer = try await resolver.resolvePlayback(
                channelLogin: " GoTaGa ",
                oauthToken: "unused",
                adProtection: mode
            )
            #expect(offer.masterURL == masterURL)
            #expect(offer.delivery == .communityProxy)
            #expect(offer.maxVideoHeight == 1080)
            #expect(offer.qualities.count == 1)
            #expect(offer.httpHeaders["Authorization"] == nil)
        }

        let url = try await resolver.resolveHLSURL(
            channelLogin: "gotaga",
            oauthToken: "unused",
            adProtection: .off
        )
        #expect(url == masterURL)
    }

    @Test func proxyFailuresPropagateForEveryLegacyMode() async {
        for error in [TwitchError.proxyUnavailable, TwitchError.proxyPassthrough] {
            let resolver = TwitchStreamResolver { _, _ in
                throw error
            }
            for mode in TwitchAdProtectionMode.allCases {
                await #expect(throws: error) {
                    _ = try await resolver.resolvePlayback(
                        channelLogin: "gotaga",
                        oauthToken: "unused",
                        adProtection: mode
                    )
                }
            }
        }
    }

    @Test func directMasterURLIsRejected() async throws {
        let directURL = try #require(URL(string: "https://usher.ttvnw.net/api/v2/channel/hls/gotaga.m3u8"))
        let resolver = TwitchStreamResolver { _, _ in
            TwitchResolvedMaster(url: directURL, playlistBody: "#EXTM3U")
        }

        await #expect(throws: TwitchError.proxyUnavailable) {
            _ = try await resolver.resolvePlayback(channelLogin: "gotaga")
        }
    }

    @Test func proxyHeadersExcludeOAuthCredentials() {
        let headers = TwitchAdFreePlaylistResolver.streamHeaders
        #expect(headers.keys.contains { $0.lowercased() == "authorization" } == false)
        #expect(headers.keys.contains { $0.lowercased() == "proxy-authorization" } == false)
        #expect(headers.values.contains { $0.contains("OAuth ") || $0.contains("Bearer ") } == false)
    }
}
