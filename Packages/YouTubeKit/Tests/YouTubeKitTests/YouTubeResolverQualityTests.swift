import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

@Test func manualQualityFallsBackToProgressiveWhenHLSManifestIsUnavailable() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/master.m3u8",
                "formats": [
                    ["url": "https://media.example/720.mp4", "itag": 22, "height": 720],
                    ["url": "https://media.example/1080.mp4", "itag": 137, "height": 1080],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: true), client("ANDROID", hls: false)]
    )

    let stream = try await resolver.resolve(videoID: videoID, maximumHeight: 1080)

    #expect(stream.url.absoluteString == "https://media.example/1080.mp4")
    #expect(stream.kind == .progressive)
    #expect(stream.clientName == "FIRST")
    #expect(stream.selectedQuality?.height == 1080)
    #expect(await http.recordedRequests().count == 1)
}

@Test func requestedMaximumHeightFallsBackToTheNextProgressiveClient() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [
                    ["url": "https://media.example/first-1080.mp4", "itag": 137, "height": 1080],
                ],
            ],
        ])),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [
                    ["url": "https://media.example/second-720.mp4", "itag": 22, "height": 720],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("ANDROID", hls: false), client("SECOND", hls: false)]
    )

    let stream = try await resolver.resolve(videoID: videoID, maximumHeight: 720)

    #expect(stream.url.absoluteString == "https://media.example/second-720.mp4")
    #expect(stream.clientName == "SECOND")
    #expect(stream.selectedQuality?.height == 720)
    #expect(await http.recordedRequests().count == 2)
}

@Test func requestedMaximumHeightSelectsLowerProgressiveFallback() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [
                    ["url": "https://media.example/360.mp4", "itag": 18, "height": 360],
                    ["url": "https://media.example/720.mp4", "itag": 22, "height": 720],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("ANDROID", hls: false)])

    let stream = try await resolver.resolve(videoID: videoID, maximumHeight: 1080)

    #expect(stream.url.absoluteString == "https://media.example/720.mp4")
    #expect(stream.selectedQuality?.height == 720)
    #expect(stream.requestedMaximumHeight == 1080)
}

@Test func requestedMaximumHeightRejectsWhenOnlyHigherFormatsExist() async {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [
                    ["url": "https://media.example/360.mp4", "itag": 18, "height": 360],
                    ["url": "https://media.example/720.mp4", "itag": 22, "height": 720],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("ANDROID", hls: false)])

    do {
        _ = try await resolver.resolve(videoID: videoID, maximumHeight: 144)
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? YouTubeError == .noPlayableStream)
    }
}

@Test func manualHLSQualityWritesSingleRenditionMasterAndPreservesAudio() async throws {
    let baseURL = try #require(URL(string: "https://media.example/master.m3u8"))
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": ["hlsManifestUrl": baseURL.absoluteString],
        ])),
        .text(testHLSManifest),
    ])
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: true)],
        manifestDirectory: directory
    )

    let stream = try await resolver.resolve(videoID: videoID, maximumHeight: 720)
    let body = try String(contentsOf: stream.url, encoding: .utf8)

    #expect(stream.kind == .hls)
    #expect(stream.isLocalManifest)
    #expect(stream.url.scheme == "file")
    #expect(stream.selectedQuality?.height == 720)
    #expect(stream.requestedMaximumHeight == 720)
    #expect(body.components(separatedBy: "#EXT-X-STREAM-INF:").count == 2)
    #expect(body.contains("https://media.example/720/index.m3u8"))
    #expect(!body.contains("https://media.example/1080/index.m3u8"))
    #expect(body.contains("https://media.example/audio/en.m3u8"))
    #expect(!body.contains("#EXT-X-I-FRAME-STREAM-INF"))
    #expect(await http.allRecordedRequests().count == 2)
}

@Test func automaticHLSKeepsMasterAndExposesRenditions() async throws {
    let baseURL = try #require(URL(string: "https://media.example/master.m3u8"))
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": ["hlsManifestUrl": baseURL.absoluteString],
        ])),
        .text(testHLSManifest),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.url == baseURL)
    #expect(!stream.isLocalManifest)
    #expect(stream.selectedQuality == nil)
    #expect(stream.qualityOptions.map(\.height) == [360, 720, 1080])
}

@Test func resolverReportsFailedAndSuccessfulClientAttempts() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "UNPLAYABLE", "reason": "PO token required"],
        ])),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [["url": "https://media.example/360.mp4", "itag": 18, "height": 360]],
            ],
        ])),
    ])
    let reporter = MockReporter()
    let resolutionID = UUID()
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: false), client("SECOND", hls: false)],
        reporter: reporter,
        resolutionID: resolutionID
    )

    let stream = try await resolver.resolve(videoID: videoID, maximumHeight: 360)
    let attempts = reporter.recordedAttempts()

    #expect(stream.resolutionID == resolutionID)
    #expect(attempts.count == 2)
    #expect(attempts[0].resolutionID == resolutionID)
    #expect(attempts[1].resolutionID == resolutionID)
    #expect(!attempts[0].succeeded)
    #expect(attempts[0].poTokenRequired == true)
    #expect(attempts[1].succeeded)
    #expect(attempts[1].poTokenRequired == false)
    #expect(attempts[1].selectedHeight == 360)
    #expect(attempts.allSatisfy { $0.endpoint == YouTubeResolver.playerEndpoint })
}
