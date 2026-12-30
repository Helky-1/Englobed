import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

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
