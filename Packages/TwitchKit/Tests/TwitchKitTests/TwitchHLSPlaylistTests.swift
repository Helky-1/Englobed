import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch HLS master parser")
struct TwitchHLSPlaylistTests {
    private let master = URL(string: "https://eu.luminous.dev/live/example")!

    @Test func parsesLadderIncluding1440pAndSource() {
        let body = """
        #EXTM3U
        #EXT-X-TWITCH-INFO:NODE="video-edge"
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="chunked",NAME="1440p60 (source)",AUTOSELECT=YES,DEFAULT=YES
        #EXT-X-STREAM-INF:BANDWIDTH=8500000,RESOLUTION=2560x1440,CODECS="avc1.640032,mp4a.40.2",VIDEO="chunked",FRAME-RATE=60.000
        https://video.example/chunked/index-dvr.m3u8
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="1080p60",NAME="1080p60",AUTOSELECT=YES,DEFAULT=YES
        #EXT-X-STREAM-INF:BANDWIDTH=6000000,RESOLUTION=1920x1080,CODECS="avc1.64002A,mp4a.40.2",VIDEO="1080p60",FRAME-RATE=60.000
        https://video.example/1080p60/index-dvr.m3u8
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="720p60",NAME="720p60",AUTOSELECT=YES,DEFAULT=YES
        #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720,CODECS="avc1.4D401F,mp4a.40.2",VIDEO="720p60",FRAME-RATE=60.000
        relative/720p60/index-dvr.m3u8
        #EXT-X-MEDIA:TYPE=VIDEO,GROUP-ID="audio_only",NAME="Audio Only",AUTOSELECT=NO,DEFAULT=NO
        #EXT-X-STREAM-INF:BANDWIDTH=160000,CODECS="mp4a.40.2",VIDEO="audio_only"
        https://video.example/audio_only/index-dvr.m3u8
        """

        let qualities = TwitchHLSMasterParser.parse(body: body, masterURL: master)
        #expect(qualities.count == 4)
        #expect(qualities[0].height == 1440)
        #expect(qualities[0].isSource)
        #expect(qualities[0].playlistURL?.absoluteString == "https://video.example/chunked/index-dvr.m3u8")
        #expect(qualities[1].height == 1080)
        #expect(qualities[2].height == 720)
        #expect(qualities[2].playlistURL?.absoluteString == "https://eu.luminous.dev/live/relative/720p60/index-dvr.m3u8")
        #expect(qualities[3].isAudioOnly)
        #expect(qualities[3].id == "audio")
    }

    @Test func preferencePicksExactHeightThenFallsBack() {
        let qualities = TwitchHLSMasterParser.parse(
            body: """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=8000000,RESOLUTION=2560x1440,FRAME-RATE=60
            https://cdn.example/1440.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,FRAME-RATE=60
            https://cdn.example/1080.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,FRAME-RATE=60
            https://cdn.example/720.m3u8
            """,
            masterURL: master
        )
        let offer = TwitchPlaybackOffer(masterURL: master, qualities: qualities)

        let max = TwitchQualityPreference.max.pick(from: offer)
        #expect(max.url.absoluteString.contains("1440"))

        let want1080 = TwitchQualityPreference.height(1080).pick(from: offer)
        #expect(want1080.url.absoluteString.contains("1080"))

        let want1600Missing = TwitchQualityPreference.height(1600).pick(from: offer)
        #expect(want1600Missing.url.absoluteString.contains("1440"))

        let want480Missing = TwitchQualityPreference.height(480).pick(from: offer)
        #expect(want480Missing.url.absoluteString.contains("720"))

        let auto = TwitchQualityPreference.auto.pick(from: offer)
        #expect(auto.qualityID == "auto")
        #expect(auto.url == master)
    }

    @Test func menuStartsWithAuto() {
        let offer = TwitchPlaybackOffer(
            masterURL: master,
            qualities: [
                TwitchStreamQuality(id: "source", label: "1080p60 (source)", height: 1080, playlistURL: master, isSource: true)
            ]
        )
        #expect(offer.menuQualities.first?.isAuto == true)
        #expect(offer.menuQualities.count == 2)
    }
}
