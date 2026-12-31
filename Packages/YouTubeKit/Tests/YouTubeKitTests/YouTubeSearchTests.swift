import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor SearchMockHTTP: YouTubeHTTPPerforming {
    enum Step {
        case json(Data, status: Int = 200)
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

private func searchJSONData(_ value: String) -> Data {
    Data(value.utf8)
}

private let searchResultsJSON = #"""
{
  "contents": {
    "twoColumnSearchResultsRenderer": {
      "primaryContents": {
        "sectionListRenderer": {
          "contents": [
            { "itemSectionRenderer": { "contents": [
              { "videoRenderer": {
                "videoId": "abcdefghijk",
                "title": { "runs": [ { "text": "First result" } ] },
                "longBylineText": { "runs": [ { "text": "First channel" } ] },
                "lengthText": { "simpleText": "3:45" },
                "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg" } ] }
              } },
              { "reelItemRenderer": {} },
              { "videoRenderer": {
                "videoId": "IVT3FcNtH1A",
                "title": { "runs": [ { "text": "Second result" } ] },
                "shortBylineText": { "runs": [ { "text": "Second channel" } ] },
                "lengthSeconds": "717",
                "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/IVT3FcNtH1A/hqdefault.jpg" } ] }
              } }
            ] } },
            { "itemSectionRenderer": { "contents": [
              { "videoRenderer": {
                "videoId": "abcdefghijk",
                "title": { "runs": [ { "text": "Duplicate result" } ] }
              } },
              { "videoRenderer": {
                "videoId": "G_ubF-FALIw",
                "title": { "runs": [ { "text": "Third result" } ] },
                "longBylineText": { "runs": [ { "text": "Third channel" } ] },
                "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/G_ubF-FALIw/hqdefault.jpg" } ] }
              } }
            ] } }
          ]
        }
      }
    }
  }
}
"""#

@Test func discoverySearchPreservesOrderDeduplicatesAndLimits() async throws {
    let http = SearchMockHTTP([
        .json(searchJSONData(searchResultsJSON)),
        .json(searchJSONData(searchResultsJSON)),
        .json(searchJSONData(searchResultsJSON)),
    ])
    let client = YouTubeDiscoveryClient(http: http, clientVersion: "2.20250101.00.00")

    let page = try await client.searchPage("daft punk", limit: 5)
    let limited = try await client.searchPage("daft punk", limit: 2)
    let zero = try await client.searchPage("daft punk", limit: 0)
    let items = page.items

    #expect(items.map(\.id) == ["video:abcdefghijk", "video:IVT3FcNtH1A", "video:G_ubF-FALIw"])
    #expect(items[0].title == "First result")
    #expect(items[0].subtitle == "First channel")
    #expect(items[0].video?.durationSeconds == 225)
    #expect(limited.items.map(\.id) == ["video:abcdefghijk", "video:IVT3FcNtH1A"])
    #expect(zero.isEmpty)
}

@Test func discoverySearchPostsTrimmedQueryAndAppliesLimit() async throws {
    let http = SearchMockHTTP([.json(searchJSONData(searchResultsJSON))])
    let client = YouTubeDiscoveryClient(http: http, clientVersion: "2.20250101.00.00")

    let page = try await client.searchPage("  daft punk  ", limit: 2)

    #expect(page.items.count == 2)
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    let request = requests[0]
    #expect(request.url?.absoluteString.hasPrefix("https://www.youtube.com/youtubei/v1/search") == true)
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Name") == "1")
    let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    #expect(body["query"] as? String == "daft punk")
    let context = (body["context"] as? [String: Any])?["client"] as? [String: Any]
    #expect(context?["clientName"] as? String == "WEB")
}

@Test func discoverySearchDoesNotCallNetworkForEmptyQuery() async throws {
    let http = SearchMockHTTP([])
    let client = YouTubeDiscoveryClient(http: http)

    let page = try await client.searchPage("   ")

    #expect(page.isEmpty)
    #expect(page.source == .search)
    let requests = await http.recordedRequests()
    #expect(requests.isEmpty)
}

@Test func discoverySearchAddsTypeFilterOnlyToInitialPage() async throws {
    let http = SearchMockHTTP([
        .json(searchJSONData(searchResultsJSON)),
        .json(searchJSONData(searchResultsJSON)),
    ])
    let client = YouTubeDiscoveryClient(http: http, clientVersion: "2.20250101.00.00")

    _ = try await client.searchPage("daft punk", filter: .channels)
    _ = try await client.searchPage("daft punk", continuation: "next-page", filter: .channels)

    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
    let firstBody = try #require(requests[0].httpBody)
    let secondBody = try #require(requests[1].httpBody)
    let first = try #require(JSONSerialization.jsonObject(with: firstBody) as? [String: Any])
    let second = try #require(JSONSerialization.jsonObject(with: secondBody) as? [String: Any])
    #expect(first["query"] as? String == "daft punk")
    #expect(first["params"] as? String == YouTubeSearchFilter.channels.params)
    #expect(second["continuation"] as? String == "next-page")
    #expect(second["params"] == nil)
    #expect(second["query"] == nil)
}

@Test func searchPagesAppendWithoutDuplicateIdentity() throws {
    let answer = try #require(JSONSerialization.jsonObject(with: searchJSONData(searchResultsJSON)) as? [String: Any])
    let first = YouTubeDiscoveryPageParser.page(from: answer, limit: 2, source: .search)
    let second = YouTubeDiscoveryPageParser.page(from: answer, limit: 5, source: .search)

    let merged = first.appending(second)

    #expect(Array(merged.items.map(\.id).prefix(2)) == first.items.map(\.id))
    #expect(merged.items.count == 3)
    #expect(Set(merged.items.map(\.id)).count == merged.items.count)
}
