import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

actor MockHTTP: YouTubeHTTPPerforming {
    enum Step {
        case json(Data, status: Int = 200)
        case text(String, status: Int = 200)
        case transport
    }

    private var steps: [Step]
    private var requests: [URLRequest] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard let url = request.url else { throw URLError(.badServerResponse) }
        guard !steps.isEmpty else { throw URLError(.badServerResponse) }
        let step = steps.removeFirst()
        switch step {
        case .transport:
            throw URLError(.notConnectedToInternet)
        case .json(let data, let status):
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else {
                throw URLError(.badServerResponse)
            }
            return (data, response)
        case .text(let text, let status):
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else {
                throw URLError(.badServerResponse)
            }
            return (Data(text.utf8), response)
        }
    }

    func recordedRequests() -> [URLRequest] {
        requests.filter { $0.url?.path.hasSuffix("/player") == true }
    }

    func allRecordedRequests() -> [URLRequest] {
        requests
    }
}

final class MockReporter: YouTubePlaybackReporting, @unchecked Sendable {
    private let lock = NSLock()
    private var attempts: [YouTubePlaybackAttempt] = []
    private var events: [YouTubeDiagnosticEvent] = []

    func record(_ attempt: YouTubePlaybackAttempt) {
        lock.lock()
        attempts.append(attempt)
        lock.unlock()
    }

    func record(event: YouTubeDiagnosticEvent) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    func recordedAttempts() -> [YouTubePlaybackAttempt] {
        lock.lock()
        defer { lock.unlock() }
        return attempts
    }

    func recordedEvents() -> [YouTubeDiagnosticEvent] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

func json(_ value: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: value)
}

func client(_ name: String, hls: Bool) -> YouTubeClientProfile {
    YouTubeClientProfile(
        name: name,
        id: name == "FIRST" ? "1" : "2",
        version: "1.0",
        userAgent: "TestAgent/1.0",
        prefersHLS: hls
    )
}

let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

let testHLSManifest = """
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="English",URI="audio/en.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=500000,RESOLUTION=640x360,AUDIO="audio"
360/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=1280x720,AUDIO="audio"
720/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=4000000,RESOLUTION=1920x1080,AUDIO="audio"
1080/index.m3u8
#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=100000,RESOLUTION=1280x720,URI="iframe.m3u8"
"""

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

@Test func resolverCarriesExistingChannelMetadataIntoPlayback() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "videoDetails": [
                "videoId": videoID.rawValue,
                "title": "Video",
                "author": "Channel",
                "channelId": "UC0123456789012345678901",
            ],
            "streamingData": [
                "formats": [["url": "https://media.example/video.mp4", "height": 360]],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(http: http, clients: [client("ANDROID", hls: false)])

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.channelID == "UC0123456789012345678901")
    #expect(stream.channelName == "Channel")
}

@Test func reportsSafeMetadataForEachPlayerClient() async throws {
    let http = MockHTTP([
        .json(Data(), status: 503),
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "hlsManifestUrl": "https://media.example/master.m3u8",
                "formats": [
                    ["url": "https://media.example/360.mp4", "height": 360],
                    ["url": "https://media.example/720.mp4", "height": 720],
                ],
            ],
        ])),
    ])
    let reporter = MockReporter()
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: false), client("SECOND", hls: false)],
        reporter: reporter
    )

    let stream = try await resolver.resolve(videoID: videoID)

    #expect(stream.kind == .progressive)
    let events = reporter.recordedEvents()
    let responses = events.filter { $0.stage == "player.response" }
    #expect(responses.count == 2)
    #expect(responses[0].httpStatus == 503)
    #expect(responses[1].formatCount == 2)
    let failure = try #require(events.first { $0.stage == "player.failure" })
    #expect(failure.clientName == "FIRST")
    #expect(failure.clientVersion == "1.0")
    #expect(failure.httpStatus == 503)
    let success = try #require(events.first { $0.stage == "player.success" })
    #expect(success.clientName == "SECOND")
    #expect(success.clientVersion == "1.0")
    #expect(success.httpStatus == 200)
    #expect(success.visitorDataPresent == false)
    #expect(success.streamingDataPresent == true)
    #expect(success.hlsManifestURLPresent == true)
    #expect(success.formatCount == 2)
    let selection = try #require(events.first { $0.stage == "format.selected" })
    #expect(selection.selectedHeight == 720)
    #expect(selection.streamKind == .progressive)
    #expect(events.allSatisfy { !String(describing: $0).contains("https://") })
}

@Test func reportsRawPlayabilityWithoutExposingVisitorData() async throws {
    let answer: [String: Any] = [
        "playabilityStatus": [
            "status": "UNPLAYABLE",
            "reason": "Service unavailable",
        ],
        "responseContext": ["visitorData": "visitor-123"],
    ]
    let http = MockHTTP([.json(json(answer)), .json(json(answer))])
    let reporter = MockReporter()
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("FIRST", hls: false)],
        reporter: reporter
    )

    do {
        _ = try await resolver.resolve(videoID: videoID)
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? YouTubeError == .playability("UNPLAYABLE: Service unavailable"))
    }

    let events = reporter.recordedEvents()
    let responses = events.filter { $0.stage == "player.response" }
    #expect(responses.count == 2)
    #expect(responses.allSatisfy { $0.visitorDataPresent == true })
    let failure = try #require(events.first { $0.stage == "player.failure" })
    #expect(failure.httpStatus == 200)
    #expect(failure.playabilityStatus == "UNPLAYABLE")
    #expect(failure.playabilityReason == "Service unavailable")
    #expect(failure.visitorDataPresent == true)
    #expect(events.allSatisfy { !String(describing: $0).contains("visitor-123") })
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
