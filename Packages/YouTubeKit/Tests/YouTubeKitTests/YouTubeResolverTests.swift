import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor MockHTTP: YouTubeHTTPPerforming {
    enum Step {
        case json(Data, status: Int = 200)
        case transport
    }

    private var steps: [Step]
    private var requests: [URLRequest] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard !steps.isEmpty else { throw URLError(.badServerResponse) }
        let step = steps.removeFirst()
        switch step {
        case .transport:
            throw URLError(.notConnectedToInternet)
        case .json(let data, let status):
            guard let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else {
                throw URLError(.badServerResponse)
            }
            return (data, response)
        }
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

private func json(_ value: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: value)
}

private func client(_ name: String, hls: Bool) -> YouTubeClientProfile {
    YouTubeClientProfile(
        name: name,
        id: name == "FIRST" ? "1" : "2",
        version: "1.0",
        userAgent: "TestAgent/1.0",
        prefersHLS: hls
    )
}

private let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

@Test func fallsBackToTheNextClient() async throws {
    let http = MockHTTP([
        .json(json(["playabilityStatus": ["status": "ERROR"]])) ,
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [["url": "https://media.example/progressive.mp4"]],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: true), client("SECOND", hls: false)]
    )

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.url.absoluteString == "https://media.example/progressive.mp4")
    #expect(stream.kind == .progressive)
    #expect(stream.clientName == "SECOND")
    #expect(stream.captionTracks.isEmpty)
    #expect(stream.audioTracks.isEmpty)
    #expect(stream.httpHeaders["User-Agent"] == "TestAgent/1.0")
    #expect(await http.recordedRequests().count == 2)
}

@Test func retriesWithVisitorDataAndReadsAudioLanguage() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "UNPLAYABLE"],
            "responseContext": ["visitorData": "visitor-123"],
        ])),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/master.m3u8",
                "adaptiveFormats": [
                    ["audioTrack": ["id": "en-US.4", "audioIsDefault": true]],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    let stream = try await resolver.resolve(videoID: videoID)
    let requests = await http.recordedRequests()

    #expect(stream.kind == .hls)
    #expect(stream.originalLanguage == "en-US")
    #expect(stream.audioTracks.count == 1)
    #expect(stream.audioTracks[0].languageCode == "en-US")
    #expect(stream.audioTracks[0].isDefault)
    #expect(requests.count == 2)
    #expect(requests[1].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "visitor-123")
}

@Test func originalLanguagePrefersDefaultAudioTrack() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/master.m3u8",
                "adaptiveFormats": [
                    ["audioTrack": ["id": "fr.2", "audioIsDefault": false]],
                    ["audioTrack": ["id": "en-US.4", "audioIsDefault": true]],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.originalLanguage == "en-US")
}

@Test func originalLanguageFallsBackToFirstAudioTrack() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/master.m3u8",
                "adaptiveFormats": [
                    ["audioTrack": ["id": "fr.2", "audioIsDefault": false]],
                    ["audioTrack": ["id": "en-US.4", "audioIsDefault": false]],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.originalLanguage == "fr")
    #expect(stream.audioTracks.map(\.languageCode) == ["fr", "en-US"])
}

@Test func mapsHTTPFailuresAndExhaustsClients() async {
    let http = MockHTTP([.json(Data(), status: 503)])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    do {
        _ = try await resolver.resolve(videoID: videoID)
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? YouTubeError == .httpStatus(503))
    }
}

@Test func rejectsAnOKAnswerWithoutAStream() async {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [:],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    do {
        _ = try await resolver.resolve(videoID: videoID)
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? YouTubeError == .noPlayableStream)
    }
}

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

@Test func selectsRequestedProgressiveItagInsteadOfHLSOrAutomaticQuality() async throws {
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

    let stream = try await resolver.resolve(videoID: videoID, itag: 137)

    #expect(stream.url.absoluteString == "https://media.example/1080.mp4")
    #expect(stream.kind == .progressive)
    #expect(stream.clientName == "ANDROID")
    #expect(await http.recordedRequests().count == 1)
}

@Test func requestedProgressiveItagFallsBackToTheNextProgressiveClient() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [
                    ["url": "https://media.example/first-720.mp4", "itag": 22, "height": 720],
                ],
            ],
        ])),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [
                    ["url": "https://media.example/second-1080.mp4", "itag": 137, "height": 1080],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("ANDROID", hls: false), client("SECOND", hls: false)]
    )

    let stream = try await resolver.resolve(videoID: videoID, itag: 137)

    #expect(stream.url.absoluteString == "https://media.example/second-1080.mp4")
    #expect(stream.clientName == "SECOND")
    #expect(await http.recordedRequests().count == 2)
}

@Test func requestedProgressiveItagDoesNotFallBackToAutomaticQuality() async {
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
        _ = try await resolver.resolve(videoID: videoID, itag: 137)
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? YouTubeError == .noPlayableStream)
    }
}

@Test func detailsDoNotRequireStreamingData() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "videoDetails": [
                "videoId": videoID.rawValue,
                "title": "Metadata only",
                "shortDescription": "Description",
                "author": "Channel",
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("FIRST", hls: true)])

    let details = try await resolver.details(videoID: videoID)

    #expect(details.title == "Metadata only")
    #expect(details.description == "Description")
    #expect(details.channelName == "Channel")
    #expect(await http.recordedRequests().count == 1)
}

@Test func detailsFallBackToTheNextClient() async throws {
    let http = MockHTTP([
        .json(json(["playabilityStatus": ["status": "ERROR"]])),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "videoDetails": [
                "videoId": videoID.rawValue,
                "title": "Second client",
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: true), client("SECOND", hls: false)]
    )

    let details = try await resolver.details(videoID: videoID)

    #expect(details.title == "Second client")
    #expect(await http.recordedRequests().count == 2)
}

@Test func resolverExposesCaptionTracks() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [["url": "https://media.example/progressive.mp4"]],
            ],
            "captions": [
                "playerCaptionsTracklistRenderer": [
                    "captionTracks": [
                        [
                            "id": "en",
                            "languageCode": "en",
                            "name": ["simpleText": "English"],
                            "baseUrl": "https://media.example/captions/en?v=abc",
                        ],
                    ],
                ],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("ANDROID", hls: false)])

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.captionTracks.count == 1)
    #expect(stream.captionTracks[0].languageCode == "en")
    #expect(stream.captionTracks[0].name == "English")
}

@Test func resolverPropagatesCurrentLiveStatus() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "videoDetails": [
                "isLive": true,
                "isLiveContent": true,
                "lengthSeconds": "0",
            ],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/live.m3u8",
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("VISIONOS", hls: true)])

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.isLive)
    #expect(stream.kind == .hls)
}

@Test func resolverSkipsProgressiveFallbackForLivePlayback() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "videoDetails": ["isLive": true, "lengthSeconds": "0"],
            "streamingData": [
                "formats": [["url": "https://media.example/live-progressive.mp4"]],
            ],
        ])),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "videoDetails": ["isLive": true, "lengthSeconds": "0"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/live.m3u8",
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("ANDROID", hls: false), client("VISIONOS", hls: true)]
    )

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.isLive)
    #expect(stream.kind == .hls)
    #expect(stream.url.absoluteString == "https://media.example/live.m3u8")
    #expect(await http.recordedRequests().count == 2)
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
