import Foundation
import Testing
@testable import YouTubeKit

@Test func parsesProgressiveFormatsInSourceOrder() {
    let streaming: [String: Any] = [
        "formats": [
            [
                "url": "https://media.example/360.mp4?signature=a%2Bb",
                "itag": 18,
                "height": 360,
                "bitrate": 500,
                "mimeType": "video/mp4; codecs=\"avc1.42001E\"",
                "qualityLabel": "360p",
            ],
            [
                "url": "https://media.example/720.mp4",
                "itag": 22,
                "height": 720,
                "averageBitrate": 2_000,
                "qualityLabel": "720p",
            ],
            [
                "itag": 137,
                "height": 1080,
                "signatureCipher": "cipher=abc",
            ],
        ],
    ]

    let formats = YouTubeProgressiveParser.formats(from: streaming)

    #expect(formats.count == 2)
    #expect(formats.map(\.id) == ["18", "22"])
    #expect(formats[0].url.absoluteString == "https://media.example/360.mp4?signature=a%2Bb")
    #expect(formats[0].height == 360)
    #expect(formats[0].bitrate == 500)
    #expect(formats[0].mimeType == "video/mp4; codecs=\"avc1.42001E\"")
    #expect(formats[0].qualityLabel == "360p")
    #expect(formats[1].bitrate == 2_000)
    #expect(YouTubeProgressiveParser.formats(from: [:]).isEmpty)
}

@Test func progressiveFormatIDFallsBackToURL() {
    let url = URL(string: "https://media.example/no-itag.mp4")!
    let format = YouTubeProgressiveFormat(url: url)

    #expect(format.id == url.absoluteString)
    #expect(format.itag == nil)
    #expect(format.height == nil)
    #expect(format.bitrate == nil)
}

@Test func automaticProgressiveFormatHonorsHeightCapAndBitrate() {
    let formats = [
        progressiveFormat(height: 360, bitrate: 500, itag: 18, name: "360"),
        progressiveFormat(height: 1080, bitrate: 9_000, itag: 137, name: "1080"),
        progressiveFormat(height: 720, bitrate: 2_000, itag: 22, name: "720-low"),
        progressiveFormat(height: 720, bitrate: 3_000, itag: 23, name: "720-high"),
    ]

    #expect(YouTubePlaybackPolicy.automaticProgressiveFormat(in: formats)?.id == "23")
    #expect(YouTubePlaybackPolicy.automaticProgressiveFormat(
        in: formats,
        maximumHeight: 360
    )?.id == "18")
}

@Test func automaticProgressiveFormatFallsBackToFirstWithoutCappedHeight() {
    let formats = [
        progressiveFormat(height: nil, bitrate: 100, itag: 1, name: "unknown"),
        progressiveFormat(height: 1080, bitrate: 9_000, itag: 137, name: "1080"),
    ]

    #expect(YouTubePlaybackPolicy.automaticProgressiveFormat(in: formats)?.id == "1")
    #expect(YouTubePlaybackPolicy.automaticProgressiveFormat(in: []) == nil)
}

private func progressiveFormat(
    height: Int?,
    bitrate: Int,
    itag: Int,
    name: String
) -> YouTubeProgressiveFormat {
    YouTubeProgressiveFormat(
        url: URL(string: "https://media.example/\(name).mp4")!,
        itag: itag,
        height: height,
        bitrate: bitrate
    )
}
