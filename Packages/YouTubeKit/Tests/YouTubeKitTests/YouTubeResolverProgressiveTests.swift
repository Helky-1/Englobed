import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

@Test func selectsHighestProgressiveQualityUpTo720p() async throws {
    let stream = try await resolveProgressive(formats: [
        ["url": "https://media.example/360.mp4", "height": 360, "bitrate": 500],
        ["url": "https://media.example/1080.mp4", "height": 1080, "bitrate": 9_000],
        ["url": "https://media.example/720-low.mp4", "height": 720, "bitrate": 2_000],
        ["url": "https://media.example/720-high.mp4", "height": 720, "bitrate": 3_000],
    ])

    #expect(stream.url.absoluteString == "https://media.example/720-high.mp4")
    #expect(stream.progressiveFormats.map(\.height) == [360, 1080, 720, 720])
}

@Test func progressiveQualityTiePreservesSourceOrder() async throws {
    let stream = try await resolveProgressive(formats: [
        ["url": "https://media.example/first-720.mp4", "height": 720, "bitrate": 2_000],
        ["url": "https://media.example/second-720.mp4", "height": 720, "bitrate": 2_000],
    ])

    #expect(stream.url.absoluteString == "https://media.example/first-720.mp4")
}

@Test func progressiveQualityFallsBackToFirstFormatWithoutCappedHeight() async throws {
    let stream = try await resolveProgressive(formats: [
        ["url": "https://media.example/unknown.mp4", "bitrate": 100],
        ["url": "https://media.example/1080.mp4", "height": 1080, "bitrate": 9_000],
    ])

    #expect(stream.url.absoluteString == "https://media.example/unknown.mp4")
}

@Test func automaticResolutionRemainsAvailableOnResolvingExistential() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/master.m3u8",
                "formats": [
                    ["url": "https://media.example/720.mp4", "itag": 22, "height": 720],
                ],
            ],
        ])),
    ])
    let resolver: any YouTubeResolving = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: true), client("ANDROID", hls: false)]
    )

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.url.absoluteString == "https://media.example/master.m3u8")
    #expect(stream.kind == .hls)
    #expect(stream.clientName == "FIRST")
    #expect(await http.recordedRequests().count == 1)
}

private func resolveProgressive(formats: [[String: Any]]) async throws -> YouTubeStream {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": ["formats": formats],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("ANDROID", hls: false)])
    return try await resolver.resolve(videoID: videoID)
}
