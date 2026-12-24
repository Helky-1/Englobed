import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor DiscoveryMockHTTP: YouTubeHTTPPerforming {
    private var steps: [Data]
    private var requests: [URLRequest] = []

    init(_ steps: [Data]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard !steps.isEmpty else { throw URLError(.badServerResponse) }
        let data = steps.removeFirst()
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

private func discoveryData(_ value: String) -> Data {
    Data(value.utf8)
}

private func discoveryAnswer(_ value: String) throws -> [String: Any] {
    try JSONSerialization.jsonObject(with: discoveryData(value)) as! [String: Any]
}

private let legacyDiscoveryJSON = #"""
{
  "contents": {
    "twoColumnSearchResultsRenderer": {
      "primaryContents": {
        "sectionListRenderer": {
          "contents": [
            { "itemSectionRenderer": { "contents": [
              { "videoRenderer": {
                "videoId": "abcdefghijk",
                "title": { "simpleText": "First video" },
                "longBylineText": { "simpleText": "First channel" },
                "lengthText": { "simpleText": "3:45" },
                "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg" } ] }
              } },
              { "channelRenderer": {
                "channelId": "UC123",
                "title": { "simpleText": "Public channel" },
                "subscriberCountText": { "simpleText": "1M subscribers" },
                "videoCountText": { "runs": [ { "text": "10 videos" } ] },
                "navigationEndpoint": { "browseEndpoint": { "browseId": "UC123" } },
                "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/channel.jpg" } ] }
              } },
              { "playlistRenderer": {
                "playlistId": "PL123",
                "title": { "runs": [ { "text": "Public playlist" } ] },
                "shortBylineText": { "simpleText": "Public channel" },
                "videoCountText": { "simpleText": "12 videos" },
                "navigationEndpoint": { "browseEndpoint": { "browseId": "VLPL123" } },
                "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/playlist.jpg" } ] }
              } }
            ] } },
            { "itemSectionRenderer": { "contents": [
              { "videoRenderer": {
                "videoId": "abcdefghijk",
                "title": { "simpleText": "Duplicate video" }
              } }
            ] } }
          ]
        }
      }
    }
  }
}
"""#

private let lockupDiscoveryJSON = #"""
{
  "contents": [
    { "richItemRenderer": { "content": { "lockupViewModel": {
      "contentType": "LOCKUP_CONTENT_TYPE_VIDEO",
      "contentId": "IVT3FcNtH1A",
      "metadata": { "lockupMetadataViewModel": {
        "title": { "content": "Lockup video" },
        "metadata": { "contentMetadataViewModel": { "metadataRows": [
          { "metadataParts": [ { "text": { "content": "Lockup channel" } } ] }
        ] } }
      } },
      "contentImage": { "thumbnailViewModel": {
        "image": { "sources": [ { "url": "https://i.ytimg.com/vi/IVT3FcNtH1A/hqdefault.jpg" } ] },
        "thumbnailBadgeViewModel": { "text": "4:05" }
      } }
    } } } },
    { "richItemRenderer": { "content": { "lockupViewModel": {
      "contentType": "LOCKUP_CONTENT_TYPE_CHANNEL",
      "contentId": "UC456",
      "metadata": { "lockupMetadataViewModel": {
        "title": { "content": "Lockup channel" },
        "metadata": { "contentMetadataViewModel": { "metadataRows": [
          { "metadataParts": [ { "text": { "content": "2M subscribers" } } ] }
        ] } }
      } },
      "contentImage": { "thumbnailViewModel": {
        "image": { "sources": [ { "url": "https://i.ytimg.com/channel-lockup.jpg" } ] }
      } }
    } } } },
    { "richItemRenderer": { "content": { "lockupViewModel": {
      "contentType": "LOCKUP_CONTENT_TYPE_PLAYLIST",
      "contentId": "PL456",
      "metadata": { "lockupMetadataViewModel": {
        "title": { "content": "Lockup playlist" },
        "metadata": { "contentMetadataViewModel": { "metadataRows": [
          { "metadataParts": [ { "text": { "content": "20 videos" } } ] }
        ] } }
      } }
    } } } }
  ]
}
"""#

private let playlistCollectionJSON = #"""
{
  "contents": {
    "twoColumnBrowseResultsRenderer": {
      "tabs": [
        { "tabRenderer": { "content": { "sectionListRenderer": { "contents": [
          { "playlistVideoListRenderer": { "contents": [
            { "playlistVideoRenderer": {
              "videoId": "abcdefghijk",
              "title": { "simpleText": "Playlist video one" },
              "shortBylineText": { "simpleText": "Channel one" },
              "lengthText": { "simpleText": "2:30" }
            } },
            { "playlistVideoRenderer": {
              "videoId": "G_ubF-FALIw",
              "title": { "simpleText": "Playlist video two" },
              "shortBylineText": { "simpleText": "Channel two" },
              "lengthSeconds": "515"
            } }
          ] } }
        ] } } } }
      ],
      "secondaryContents": {
        "videoRenderer": {
          "videoId": "IVT3FcNtH1A",
          "title": { "simpleText": "Related video" }
        }
      }
    }
  }
}
"""#

@Test func discoveryParserReadsMixedLegacyResultsAndDeduplicates() throws {
    let answer = try discoveryAnswer(legacyDiscoveryJSON)

    let items = YouTubeDiscoveryParser.items(from: answer, limit: 10)

    #expect(items.count == 3)
    #expect(items[0].video?.title == "First video")
    #expect(items[0].video?.durationSeconds == 225)
    guard case .channel(let channel) = items[1] else {
        Issue.record("Expected a channel")
        return
    }
    #expect(channel.browseID == "UC123")
    #expect(channel.title == "Public channel")
    #expect(channel.subtitle == "1M subscribers · 10 videos")
    guard case .playlist(let playlist) = items[2] else {
        Issue.record("Expected a playlist")
        return
    }
    #expect(playlist.browseID == "VLPL123")
    #expect(playlist.title == "Public playlist")
    #expect(YouTubeDiscoveryParser.items(from: answer, limit: 2).count == 2)
    #expect(YouTubeDiscoveryParser.items(from: answer, limit: 0).isEmpty)
}

@Test func discoveryParserReadsCurrentLockups() throws {
    let answer = try discoveryAnswer(lockupDiscoveryJSON)

    let items = YouTubeDiscoveryParser.items(from: answer)

    #expect(items.count == 3)
    #expect(items[0].video?.title == "Lockup video")
    #expect(items[0].video?.channelName == "Lockup channel")
    #expect(items[0].video?.durationSeconds == 245)
    guard case .channel(let channel) = items[1] else {
        Issue.record("Expected a lockup channel")
        return
    }
    #expect(channel.id == "UC456")
    #expect(channel.subtitle == "2M subscribers")
    guard case .playlist(let playlist) = items[2] else {
        Issue.record("Expected a lockup playlist")
        return
    }
    #expect(playlist.browseID == "VLPL456")
    #expect(playlist.subtitle == "20 videos")
}

@Test func discoveryParserReadsPlaylistVideos() throws {
    let answer = try discoveryAnswer(playlistCollectionJSON)

    let items = YouTubeDiscoveryParser.playlistItems(from: answer)

    #expect(YouTubeDiscoveryParser.items(from: answer).count == 3)
    #expect(items.count == 2)
    #expect(items.map(\.title) == ["Playlist video one", "Playlist video two"])
    #expect(items[0].video?.durationSeconds == 150)
    #expect(items[1].video?.durationSeconds == 515)
}

@Test func discoveryClientPostsBrowseSearchAndCollectionRequests() async throws {
    let http = DiscoveryMockHTTP([
        discoveryData(legacyDiscoveryJSON),
        discoveryData(legacyDiscoveryJSON),
        discoveryData(legacyDiscoveryJSON),
        discoveryData(playlistCollectionJSON),
    ])
    let client = YouTubeDiscoveryClient(http: http, clientVersion: "2.20250101.00.00")

    _ = try await client.home()
    _ = try await client.explore(.popular)
    let results = try await client.search("  public query  ", limit: 2)
    let page = try await client.collection(
        browseID: "VLPL123",
        title: "Public playlist",
        subtitle: "Public channel"
    )

    #expect(results.count == 2)
    #expect(page.title == "Public playlist")
    #expect(page.videos.count == 2)
    let requests = await http.recordedRequests()
    #expect(requests.count == 4)
    #expect(requests[0].url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/browse") == true)
    #expect(requests[1].url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/search") == true)
    #expect(requests[2].url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/search") == true)
    #expect(requests[3].url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/browse") == true)
    let bodies = try requests.map { request in
        try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    }
    #expect(bodies[0]["browseId"] as? String == "FEwhat_to_watch")
    #expect(bodies[1]["query"] as? String == "popular")
    #expect(bodies[2]["query"] as? String == "public query")
    #expect(bodies[3]["browseId"] as? String == "VLPL123")
}

@Test func discoveryClientDoesNotSearchEmptyQuery() async throws {
    let http = DiscoveryMockHTTP([])
    let client = YouTubeDiscoveryClient(http: http)

    let items = try await client.search("   ")

    #expect(items.isEmpty)
    #expect(await http.recordedRequests().isEmpty)
}

private let shelfDiscoveryJSON = #"""
{
  "contents": [
    { "richShelfRenderer": {
      "title": { "simpleText": "Recommended" },
      "contents": [
        { "richItemRenderer": { "content": { "videoRenderer": {
          "videoId": "abcdefghijk",
          "title": { "simpleText": "Shelf video" },
          "longBylineText": { "simpleText": "Shelf channel" },
          "lengthText": { "simpleText": "3:45" }
        } } } },
        { "richItemRenderer": { "content": { "shortsLockupViewModel": {
          "onTap": { "innertubeCommand": { "reelWatchEndpoint": {
            "videoId": "G_ubF-FALIw",
            "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/G_ubF-FALIw/short.jpg" } ] }
          } } },
          "overlayMetadata": {
            "primaryText": { "content": "Short video" },
            "secondaryText": { "content": "1K views" }
          },
          "thumbnailViewModel": { "image": { "sources": [
            { "url": "https://i.ytimg.com/vi/G_ubF-FALIw/short.jpg" }
          ] } }
        } } } }
      ]
    } },
    { "continuationItemRenderer": {
      "continuationEndpoint": { "continuationCommand": { "token": "next-page" } }
    } }
  ]
}
"""#

@Test func discoveryPageReadsShelvesShortsAndContinuation() throws {
    let answer = try discoveryAnswer(shelfDiscoveryJSON)

    let page = YouTubeDiscoveryPageParser.page(from: answer, source: .browse)

    #expect(page.shelves.count == 1)
    #expect(page.shelves[0].title == "Recommended")
    #expect(page.items.count == 2)
    #expect(page.items[0].title == "Shelf video")
    #expect(page.items[1].video?.isShort == true)
    #expect(page.items[1].video?.viewCountText == "1K views")
    #expect(page.nextContinuation == "next-page")
}

@Test func discoveryHomeFallsBackToPopularWhenPersonalizationIsLimited() async throws {
    let limited = #"{"contents":[{"richSectionRenderer":{"content":{"feedNudgeRenderer":{"text":{"simpleText":"History off"}}}}}]}"#
    let http = DiscoveryMockHTTP([
        discoveryData(limited),
        discoveryData(legacyDiscoveryJSON),
    ])
    let client = YouTubeDiscoveryClient(
        http: http,
        clientVersion: "2.20250101.00.00",
        popularTitle: "Populaire"
    )

    let page = try await client.homePage()

    #expect(page.source == .popularFallback)
    #expect(page.isPersonalizationLimited)
    #expect(page.items.count == 3)
    #expect(page.shelves[0].title == "Populaire")
    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
    #expect(requests[0].url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/browse") == true)
    #expect(requests[1].url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/search") == true)
    let body = try JSONSerialization.jsonObject(with: requests[1].httpBody!) as! [String: Any]
    #expect(body["query"] as? String == "popular")
}

@Test func discoveryPageAppendingDeduplicatesAndAdvancesContinuation() throws {
    let answer = try discoveryAnswer(legacyDiscoveryJSON)
    let items = YouTubeDiscoveryParser.items(from: answer)
    let initial = YouTubeDiscoveryPage(
        shelves: [YouTubeDiscoveryShelf(id: "results", items: Array(items.prefix(1)))],
        source: .search
    )
    let next = YouTubeDiscoveryPage(
        shelves: [YouTubeDiscoveryShelf(id: "results", items: items)],
        nextContinuation: "next",
        source: .search
    )

    let merged = initial.appending(next)

    #expect(merged.items.count == 3)
    #expect(merged.nextContinuation == "next")
}

@Test func discoveryClientRefreshesLiveConfiguration() async throws {
    let html = #"{"INNERTUBE_CLIENT_VERSION":"2.20261201.00.00","INNERTUBE_API_KEY":"unit-test-configuration"}"#
    let http = DiscoveryMockHTTP([
        discoveryData(html),
        discoveryData(legacyDiscoveryJSON),
    ])
    let client = YouTubeDiscoveryClient(http: http)

    _ = try await client.home()

    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
    #expect(requests[0].url?.absoluteString == "https://www.youtube.com/")
    #expect(requests[1].url?.absoluteString.contains("key=unit-test-configuration") == true)
    #expect(requests[1].value(forHTTPHeaderField: "X-YouTube-Client-Version") == "2.20261201.00.00")
}
