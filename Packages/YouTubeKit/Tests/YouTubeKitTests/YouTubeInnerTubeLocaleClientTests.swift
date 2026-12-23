import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

@Test func resolverPostsInjectedLocale() async throws {
    let http = MockHTTP([
        .json(json([
            "playabilityStatus": ["status": "OK"],
            "streamingData": [
                "formats": [["url": "https://media.example/progressive.mp4"]],
            ],
        ])),
    ])
    let resolver = YouTubeResolver(
        http: http,
        clients: [client("ANDROID", hls: false)],
        localeProvider: { YouTubeInnerTubeLocale(hl: "fr", gl: "CA") }
    )

    _ = try await resolver.resolve(videoID: videoID)

    let requests = await http.recordedRequests()
    let request = try #require(requests.first)
    let context = try #require(try clientContext(from: request))
    #expect(context["hl"] as? String == "fr")
    #expect(context["gl"] as? String == "CA")
}

@Test func discoverySearchPostsInjectedLocale() async throws {
    let http = MockHTTP([.json(json(["contents": [:]]))])
    let client = YouTubeDiscoveryClient(
        http: http,
        clientVersion: "2.20250101.00.00",
        localeProvider: { YouTubeInnerTubeLocale(hl: "en", gl: "GB") }
    )

    _ = try await client.searchPage("journal")

    let requests = await http.allRecordedRequests()
    let request = try #require(requests.first)
    let context = try #require(try clientContext(from: request))
    #expect(context["hl"] as? String == "en")
    #expect(context["gl"] as? String == "GB")
}

@Test func upNextReadsLocaleAgainForEveryRequest() async throws {
    let http = MockHTTP([
        .json(json(["contents": [:]])),
        .json(json(["contents": [:]])),
    ])
    let box = LocaleBox(YouTubeInnerTubeLocale(hl: "fr", gl: "FR"))
    let client = YouTubeUpNextClient(http: http, localeProvider: { box.value })

    _ = try await client.upNext(videoID: videoID)
    box.value = YouTubeInnerTubeLocale(hl: "de", gl: "DE")
    _ = try await client.upNext(videoID: videoID)

    let requests = await http.allRecordedRequests()
    #expect(requests.count == 2)
    let firstRequest = try #require(requests.first)
    let lastRequest = try #require(requests.last)
    let first = try #require(try clientContext(from: firstRequest))
    let second = try #require(try clientContext(from: lastRequest))
    #expect(first["hl"] as? String == "fr")
    #expect(first["gl"] as? String == "FR")
    #expect(second["hl"] as? String == "de")
    #expect(second["gl"] as? String == "DE")
}

private func clientContext(from request: URLRequest) throws -> [String: Any]? {
    let data = try #require(request.httpBody)
    let body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    return (body?["context"] as? [String: Any])?["client"] as? [String: Any]
}

private final class LocaleBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: YouTubeInnerTubeLocale

    init(_ value: YouTubeInnerTubeLocale) {
        stored = value
    }

    var value: YouTubeInnerTubeLocale {
        get {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
        set {
            lock.lock()
            stored = newValue
            lock.unlock()
        }
    }
}
