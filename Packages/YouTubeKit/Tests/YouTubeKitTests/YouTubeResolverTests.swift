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
    #expect(requests.count == 2)
    #expect(requests[1].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "visitor-123")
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
