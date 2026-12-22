import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor OEmbedMockHTTP: YouTubeHTTPPerforming {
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

private func oEmbedJSON(_ value: String) -> Data {
    Data(value.utf8)
}

@Test func oEmbedMapsMetadataAndEncodesVideoURL() async throws {
    let http = OEmbedMockHTTP([
        .json(oEmbedJSON(#"{"title":"Video title","author_name":"Channel","thumbnail_url":"https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"}"#)),
    ])
    let client = YouTubeOEmbedClient(http: http)
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    let metadata = try await client.metadata(for: videoID)

    #expect(metadata.videoID == videoID)
    #expect(metadata.title == "Video title")
    #expect(metadata.authorName == "Channel")
    #expect(metadata.thumbnailURL == "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
    #expect(metadata.durationSeconds == nil)

    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    let request = requests[0]
    #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    let components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)
    #expect(components?.host == "www.youtube.com")
    #expect(components?.path == "/oembed")
    #expect(components?.queryItems?.first(where: { $0.name == "format" })?.value == "json")
    #expect(components?.queryItems?.first(where: { $0.name == "url" })?.value == videoID.watchURL.absoluteString)
}

@Test func oEmbedMetadataAcceptsDuration() {
    let metadata = YouTubeOEmbedMetadata(
        videoID: YouTubeVideoID("dQw4w9WgXcQ")!,
        title: "Video title",
        durationSeconds: 225
    )

    #expect(metadata.durationSeconds == 225)
}

@Test func oEmbedRejectsMissingTitle() async {
    let http = OEmbedMockHTTP([.json(oEmbedJSON(#"{"author_name":"Channel"}"#))])
    let client = YouTubeOEmbedClient(http: http)

    do {
        _ = try await client.metadata(for: YouTubeVideoID("dQw4w9WgXcQ")!)
        Issue.record("Expected metadata parsing to fail")
    } catch {
        #expect(error as? YouTubeError == .invalidResponse)
    }
}

@Test func oEmbedMapsHTTPFailures() async {
    let http = OEmbedMockHTTP([.json(Data(), status: 404)])
    let client = YouTubeOEmbedClient(http: http)

    do {
        _ = try await client.metadata(for: YouTubeVideoID("dQw4w9WgXcQ")!)
        Issue.record("Expected metadata request to fail")
    } catch {
        #expect(error as? YouTubeError == .httpStatus(404))
    }
}

@Test func oEmbedMapsTransportFailures() async {
    let http = OEmbedMockHTTP([.transport])
    let client = YouTubeOEmbedClient(http: http)

    do {
        _ = try await client.metadata(for: YouTubeVideoID("dQw4w9WgXcQ")!)
        Issue.record("Expected metadata request to fail")
    } catch {
        #expect(error as? YouTubeError == .transport)
    }
}
