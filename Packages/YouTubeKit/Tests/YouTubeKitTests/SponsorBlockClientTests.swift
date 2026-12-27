import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor SponsorBlockHTTP: YouTubeHTTPPerforming {
    enum Step {
        case response(Data, status: Int)
        case transport
    }

    private var steps: [Step]
    private var requests: [URLRequest] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard let url = request.url, !steps.isEmpty else {
            throw URLError(.badServerResponse)
        }
        switch steps.removeFirst() {
        case .transport:
            throw URLError(.notConnectedToInternet)
        case .response(let data, let status):
            guard let response = HTTPURLResponse(
                url: url,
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

private let sponsorBlockVideoID = YouTubeVideoID("dQw4w9WgXcQ")!

private func sponsorBlockJSON(_ value: Any) -> Data {
    try! JSONSerialization.data(withJSONObject: value)
}

@Test func sponsorBlockRequestsOnlySponsorAndFiltersTheResponse() async {
    let http = SponsorBlockHTTP([
        .response(sponsorBlockJSON([
            ["segment": [10.0, 20.0], "category": "sponsor", "UUID": "segment-1"],
            ["segment": [30.0, 40.0], "category": "intro", "UUID": "segment-2"],
            ["segment": [50.0, 50.0], "category": "sponsor"],
            ["segment": [-1.0, 60.0], "category": "sponsor"],
        ]), status: 200),
    ])
    let client = SponsorBlockClient(http: http)

    let segments = await client.segments(for: sponsorBlockVideoID, categories: [.sponsor])
    let requests = await http.recordedRequests()
    let queryItems = requests.first?.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems

    #expect(segments == [SponsorBlockSegment(category: .sponsor, start: 10, end: 20)])
    #expect(requests.count == 1)
    #expect(requests.first?.timeoutInterval == 10)
    #expect(requests.first?.value(forHTTPHeaderField: "Accept") == "application/json")
    #expect(queryItems?.first { $0.name == "videoID" }?.value == sponsorBlockVideoID.rawValue)
    #expect(queryItems?.first { $0.name == "categories" }?.value == "[\"sponsor\"]")
}

@Test func sponsorBlockCachesSegmentsAndMissingVideos() async {
    let segmentHTTP = SponsorBlockHTTP([
        .response(sponsorBlockJSON([
            ["segment": [10.0, 20.0], "category": "sponsor"],
        ]), status: 200),
    ])
    let segmentClient = SponsorBlockClient(http: segmentHTTP)

    let first = await segmentClient.segments(for: sponsorBlockVideoID, categories: [.sponsor])
    let second = await segmentClient.segments(for: sponsorBlockVideoID, categories: [.sponsor])

    #expect(first == second)
    #expect(first.count == 1)
    #expect(await segmentHTTP.recordedRequests().count == 1)

    let missingHTTP = SponsorBlockHTTP([.response(Data(), status: 404)])
    let missingClient = SponsorBlockClient(http: missingHTTP)

    let missingFirst = await missingClient.segments(for: sponsorBlockVideoID, categories: [.sponsor])
    let missingSecond = await missingClient.segments(for: sponsorBlockVideoID, categories: [.sponsor])

    #expect(missingFirst.isEmpty)
    #expect(missingSecond.isEmpty)
    #expect(await missingHTTP.recordedRequests().count == 1)
}

@Test func sponsorBlockDoesNotCacheFailuresOrEmptyCategoryRequests() async {
    let http = SponsorBlockHTTP([
        .transport,
        .response(sponsorBlockJSON([
            ["segment": [10.0, 20.0], "category": "sponsor"],
        ]), status: 200),
        .response(sponsorBlockJSON([
            ["segment": [10.0, 20.0], "category": "sponsor"],
        ]), status: 200),
    ])
    let client = SponsorBlockClient(http: http, cacheTTL: 0)

    let empty = await client.segments(for: sponsorBlockVideoID, categories: [])
    let failed = await client.segments(for: sponsorBlockVideoID, categories: [.sponsor])
    let succeeded = await client.segments(for: sponsorBlockVideoID, categories: [.sponsor])
    let repeated = await client.segments(for: sponsorBlockVideoID, categories: [.sponsor])

    #expect(empty.isEmpty)
    #expect(failed.isEmpty)
    #expect(succeeded.count == 1)
    #expect(repeated.count == 1)
    #expect(await http.recordedRequests().count == 3)
}

@Test func sponsorBlockRejectsInvalidHTTPResponsesAndOversizedPayloads() async {
    let statusHTTP = SponsorBlockHTTP([.response(Data(), status: 500)])
    let statusClient = SponsorBlockClient(http: statusHTTP)
    let statusSegments = await statusClient.segments(for: sponsorBlockVideoID, categories: [.sponsor])

    #expect(statusSegments.isEmpty)

    let oversizedHTTP = SponsorBlockHTTP([
        .response(Data(repeating: 0, count: 64 * 1024 + 1), status: 200),
    ])
    let oversizedClient = SponsorBlockClient(http: oversizedHTTP)
    let oversizedSegments = await oversizedClient.segments(for: sponsorBlockVideoID, categories: [.sponsor])

    #expect(oversizedSegments.isEmpty)
}

@Test func sponsorBlockRequestsEnabledCategoriesWithDocumentedWireNames() async {
    let http = SponsorBlockHTTP([
        .response(sponsorBlockJSON([
            ["segment": [10.0, 20.0], "category": "music_offtopic"],
            ["segment": [30.0, 40.0], "category": "poi_highlight"],
            ["segment": [50.0, 60.0], "category": "sponsor"],
            ["segment": [70.0, 80.0], "category": "intro"],
        ]), status: 200),
    ])
    let client = SponsorBlockClient(http: http)

    let segments = await client.segments(
        for: sponsorBlockVideoID,
        categories: [.sponsor, .highlight, .musicOffTopic]
    )
    let requests = await http.recordedRequests()
    let queryItems = requests.first?.url.flatMap {
        URLComponents(url: $0, resolvingAgainstBaseURL: false)
    }?.queryItems

    #expect(Set(segments.map(\.category)) == [.sponsor, .highlight, .musicOffTopic])
    #expect(requests.count == 1)
    #expect(queryItems?.first { $0.name == "categories" }?.value == "[\"music_offtopic\",\"poi_highlight\",\"sponsor\"]")
}
