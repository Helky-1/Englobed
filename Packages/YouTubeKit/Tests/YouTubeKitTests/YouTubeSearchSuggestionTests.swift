import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor SuggestionMockHTTP: YouTubeHTTPPerforming {
    private let data: Data
    private let status: Int
    private var requests: [URLRequest] = []

    init(_ string: String, status: Int = 200) {
        data = Data(string.utf8)
        self.status = status
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        ))
        return (data, response)
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

@Test func suggestionParserAcceptsJSONPAndDeduplicates() throws {
    let fixture = "window.google.ac.h([\"daft\",[[\"daft punk\",0],[\"Daft Punk\",0],[\"daft   punk\",0],[\"one more time\",0]]],{\"k\":1})"
    let suggestions = try YouTubeSearchSuggestionParser.suggestions(from: Data(fixture.utf8), limit: 8)

    #expect(suggestions == ["daft punk", "one more time"])
}

@Test func suggestionParserAcceptsJSONArrayAndRejectsCorruptPayload() throws {
    let fixture = "[\"query\",[\"first\",\"second\"]]"
    #expect(try YouTubeSearchSuggestionParser.suggestions(from: Data(fixture.utf8)) == ["first", "second"])
    #expect(throws: YouTubeError.invalidResponse) {
        try YouTubeSearchSuggestionParser.suggestions(from: Data("not-json".utf8))
    }
    #expect(throws: YouTubeError.invalidResponse) {
        try YouTubeSearchSuggestionParser.suggestions(
            from: Data(repeating: 0, count: YouTubeSearchSuggestionParser.maximumPayloadBytes + 1)
        )
    }
}

@Test func suggestionClientUsesInjectableHTTPAndNormalizesQuery() async throws {
    let http = SuggestionMockHTTP("[\"daft punk\",[\"daft punk\"]]")
    let client = YouTubeSearchSuggestionClient(http: http)

    let suggestions = try await client.suggestions(for: "  daft   punk  ")

    #expect(suggestions == ["daft punk"])
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    #expect(requests[0].url?.absoluteString.contains("q=daft%20punk") == true)
}

@Test func suggestionClientDoesNotCallNetworkForEmptyQuery() async throws {
    let http = SuggestionMockHTTP("[]")
    let client = YouTubeSearchSuggestionClient(http: http)

    #expect(try await client.suggestions(for: "   ").isEmpty)
    let requests = await http.recordedRequests()
    #expect(requests.isEmpty)
}
