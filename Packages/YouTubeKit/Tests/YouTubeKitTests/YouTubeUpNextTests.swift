import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

/// Mock HTTP distinct de celui de YouTubeResolverTests (privé à son fichier).
private actor UpNextMockHTTP: YouTubeHTTPPerforming {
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

private func jsonData(_ value: String) -> Data {
    Data(value.utf8)
}

/// `lockupViewModel` modélisé sur la réponse réelle de www.youtube.com/youtubei/v1/next
/// (contentId, title.content, metadataRows, badge de durée, sources de vignette).
private let lockupNextJSON = #"""
{
  "contents": {
    "twoColumnWatchNextResults": {
      "secondaryResults": {
        "secondaryResultsRenderer": {
          "contents": [
            { "lockupViewModel": {
              "contentId": "IVT3FcNtH1A",
              "contentType": "LOCKUP_CONTENT_TYPE_VIDEO",
              "contentImage": { "thumbnailViewModel": {
                "image": { "sources": [
                  { "url": "https://i.ytimg.com/vi/IVT3FcNtH1A/hqdefault.jpg?sqp=small", "width": 168, "height": 94 },
                  { "url": "https://i.ytimg.com/vi/IVT3FcNtH1A/hqdefault.jpg?sqp=big", "width": 336, "height": 188 }
                ] },
                "overlays": [
                  { "thumbnailBottomOverlayViewModel": { "badges": [
                    { "thumbnailBadgeViewModel": { "text": "11:57", "badgeStyle": "THUMBNAIL_OVERLAY_BADGE_STYLE_DEFAULT" } }
                  ] } }
                ]
              } },
              "metadata": { "lockupMetadataViewModel": {
                "title": { "content": "What If You Were Born With INFINITE IQ" },
                "metadata": { "contentMetadataViewModel": { "metadataRows": [
                  { "metadataParts": [ { "text": { "content": "Infinite IQ What If" } } ] },
                  { "metadataParts": [ { "text": { "content": "1.3M" } }, { "text": { "content": "2 days ago" } } ] }
                ] } }
              } }
            } },
            { "lockupViewModel": {
              "contentId": "G_ubF-FALIw",
              "contentType": "LOCKUP_CONTENT_TYPE_VIDEO",
              "contentImage": { "thumbnailViewModel": {
                "image": { "sources": [
                  { "url": "https://i.ytimg.com/vi/G_ubF-FALIw/hqdefault.jpg", "width": 336, "height": 188 }
                ] }
              } },
              "metadata": { "lockupMetadataViewModel": {
                "title": { "content": "Second video" },
                "metadata": { "contentMetadataViewModel": { "metadataRows": [
                  { "metadataParts": [ { "text": { "content": "Other Channel" } } ] }
                ] } }
              } }
            } },
            { "lockupViewModel": {
              "contentId": "PLaylist123",
              "contentType": "LOCKUP_CONTENT_TYPE_PLAYLIST",
              "metadata": { "lockupMetadataViewModel": { "title": { "content": "A playlist, not a video" } } }
            } },
            { "lockupViewModel": {
              "contentId": "IVT3FcNtH1A",
              "contentType": "LOCKUP_CONTENT_TYPE_VIDEO",
              "metadata": { "lockupMetadataViewModel": { "title": { "content": "Duplicate" } } }
            } }
          ]
        }
      }
    }
  }
}
"""#

/// Legacy `compactVideoRenderer` + `playlistPanelVideoRenderer`.
private let legacyNextJSON = #"""
{
  "contents": {
    "twoColumnWatchNextResults": {
      "secondaryResults": { "secondaryResultsRenderer": { "contents": [
        { "compactVideoRenderer": {
          "videoId": "abcdefghijk",
          "title": { "runs": [ { "text": "Legacy Video" } ] },
          "longBylineText": { "runs": [ { "text": "Legacy Channel" } ] },
          "lengthText": { "simpleText": "3:45" },
          "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg" } ] }
        } }
      ] } }
    }
  },
  "queueDatas": [
    { "content": { "playlistPanelRenderer": { "contents": [
      { "playlistPanelVideoRenderer": {
        "videoId": "dQw4w9WgXcQ",
        "title": { "runs": [ { "text": "Panel Video" } ] },
        "longBylineText": { "runs": [ { "text": "Panel Channel" } ] },
        "lengthSeconds": "248",
        "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg" } ] }
      } }
    ] } } }
  ]
}
"""#

@Test func parsesLockupViewModelRecommendations() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonData(lockupNextJSON)) as! [String: Any]
    let items = YouTubeUpNextParser.items(from: answer)

    // Le lockup playlist et le doublon sont exclus.
    #expect(items.count == 2)

    let first = items[0]
    #expect(first.videoID.rawValue == "IVT3FcNtH1A")
    #expect(first.title == "What If You Were Born With INFINITE IQ")
    #expect(first.channelName == "Infinite IQ What If")
    #expect(first.durationSeconds == 717)
    #expect(first.thumbnailURL == "https://i.ytimg.com/vi/IVT3FcNtH1A/hqdefault.jpg?sqp=big")

    #expect(items[1].videoID.rawValue == "G_ubF-FALIw")
    #expect(items[1].title == "Second video")
    #expect(items[1].channelName == "Other Channel")
    #expect(items[1].durationSeconds == nil)
}

@Test func parsesLegacyAndPanelRenderers() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonData(legacyNextJSON)) as! [String: Any]
    let items = YouTubeUpNextParser.items(from: answer)

    #expect(items.count == 2)
    #expect(items[0].videoID.rawValue == "abcdefghijk")
    #expect(items[0].title == "Legacy Video")
    #expect(items[0].channelName == "Legacy Channel")
    #expect(items[0].durationSeconds == 225)
    #expect(items[1].videoID.rawValue == "dQw4w9WgXcQ")
    #expect(items[1].durationSeconds == 248)
}

@Test func upNextFiltersCurrentVideoAndAppliesLimit() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonData(legacyNextJSON)) as! [String: Any]
    let currentID = YouTubeVideoID("dQw4w9WgXcQ")!
    let otherID = YouTubeVideoID("AAAAAAAAAAA")!

    let excluded = YouTubeUpNextParser.items(from: answer, excluding: currentID, limit: 5)
    let limited = YouTubeUpNextParser.items(from: answer, excluding: otherID, limit: 1)

    #expect(excluded.map(\.videoID.rawValue) == ["abcdefghijk"])
    #expect(limited.map(\.videoID.rawValue) == ["abcdefghijk"])
}

@Test func toleratesMalformedResponses() {
    #expect(YouTubeUpNextParser.items(from: [:]).isEmpty)
    #expect(YouTubeUpNextParser.items(from: ["contents": "nope"]).isEmpty)
}

@Test func upNextClientAppliesLimitAndExcludesCurrentVideo() async throws {
    let http = UpNextMockHTTP([.json(jsonData(legacyNextJSON))])
    let client = YouTubeUpNextClient(http: http, clientVersion: "2.20250101.00.00")
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    let items = try await client.upNext(videoID: videoID, limit: 1)

    #expect(items.map(\.videoID.rawValue) == ["abcdefghijk"])
}

@Test func upNextPostsWEBContextToWWW() async throws {
    let http = UpNextMockHTTP([.json(jsonData(lockupNextJSON))])
    let client = YouTubeUpNextClient(http: http, clientVersion: "2.20250101.00.00")
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    let items = try await client.upNext(videoID: videoID)

    #expect(items.count == 2)
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    let request = requests[0]
    #expect(request.url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/next") == true)
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Name") == "1")
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Version") == "2.20250101.00.00")
    #expect(request.value(forHTTPHeaderField: "Origin") == "https://www.youtube.com")

    let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    #expect(body["videoId"] as? String == "dQw4w9WgXcQ")
    let context = (body["context"] as? [String: Any])?["client"] as? [String: Any]
    #expect(context?["clientName"] as? String == "WEB")
    #expect(context?["clientVersion"] as? String == "2.20250101.00.00")
}

@Test func upNextRetriesWithVisitorData() async throws {
    let first = jsonData(#"{"responseContext": {"visitorData": "visitor-9"}, "contents": {}}"#)
    let http = UpNextMockHTTP([
        .json(first),
        .json(jsonData(lockupNextJSON)),
    ])
    let client = YouTubeUpNextClient(http: http)
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    let items = try await client.upNext(videoID: videoID)

    #expect(items.count == 2)
    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
    #expect(requests[0].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == nil)
    #expect(requests[1].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "visitor-9")
}

@Test func upNextMapsHTTPFailures() async {
    let http = UpNextMockHTTP([.json(Data(), status: 503)])
    let client = YouTubeUpNextClient(http: http)
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    do {
        _ = try await client.upNext(videoID: videoID)
        Issue.record("Expected failure")
    } catch {
        #expect(error as? YouTubeError == .httpStatus(503))
    }
}

@Test func upNextMapsTransportFailures() async {
    let http = UpNextMockHTTP([.transport])
    let client = YouTubeUpNextClient(http: http)
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    do {
        _ = try await client.upNext(videoID: videoID)
        Issue.record("Expected failure")
    } catch {
        #expect(error as? YouTubeError == .transport)
    }
}

@Test func fetchesLiveClientVersionFromYouTubeShell() async {
    let html = #"<html><script>ytcfg.set({"INNERTUBE_CLIENT_VERSION":"2.20250805.01.00"});</script></html>"#
    let http = UpNextMockHTTP([.json(jsonData(html))])
    let version = await YouTubeUpNextClient.fetchLiveClientVersion(http: http)
    #expect(version == "2.20250805.01.00")
}

@Test func liveClientVersionFallsBack() async {
    let http = UpNextMockHTTP([.json(jsonData("<html>no config</html>"))])
    let version = await YouTubeUpNextClient.fetchLiveClientVersion(http: http)
    #expect(version == YouTubeUpNextClient.fallbackClientVersion)
}
