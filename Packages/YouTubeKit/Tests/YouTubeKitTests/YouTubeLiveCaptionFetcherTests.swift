import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor CaptionHTTP: YouTubeHTTPPerforming {
    private let data: Data
    private let status: Int
    private var requests: [URLRequest] = []

    init(data: Data, status: Int = 200) {
        self.data = data
        self.status = status
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

private let captionTrack = YouTubeCaptionTrack(
    id: "en.translated.fr",
    languageCode: "fr",
    name: "French — English",
    translationLanguageCode: "fr",
    url: URL(string: "https://www.youtube.com/api/timedtext?v=abc&signature=a%2Bb%2F%3D&lang=en")!
)

@Test func liveCaptionFetcherPreservesSignedTranslationURLAndHeaders() async throws {
    let http = CaptionHTTP(data: Data("WEBVTT\n\n00:00.000 --> 00:02.000\nBonjour\n".utf8))
    let fetcher = YouTubeLiveCaptionFetcher(http: http)

    let data = try await fetcher.fetch(track: captionTrack, headers: ["User-Agent": "TestAgent"])

    #expect(data.starts(with: Data("WEBVTT".utf8)))
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    #expect(requests[0].url?.absoluteString == "https://www.youtube.com/api/timedtext?v=abc&signature=a%2Bb%2F%3D&lang=en&fmt=vtt&tlang=fr")
    #expect(requests[0].value(forHTTPHeaderField: "User-Agent") == "TestAgent")
    #expect(requests[0].cachePolicy == .reloadIgnoringLocalCacheData)
}

@Test func liveCaptionFetcherRejectsHTTPError() async {
    let http = CaptionHTTP(data: Data("WEBVTT".utf8), status: 403)
    let fetcher = YouTubeLiveCaptionFetcher(http: http)

    #expect(await captionFetchError(fetcher: fetcher) == .httpStatus(403))
}

@Test func liveCaptionFetcherRejectsOversizedAndInvalidBodies() async {
    let oversizedHTTP = CaptionHTTP(data: Data(repeating: 65, count: 33))
    let oversized = YouTubeLiveCaptionFetcher(http: oversizedHTTP, maximumBytes: 32)
    #expect(await captionFetchError(fetcher: oversized) == .responseTooLarge)

    let invalidHTTP = CaptionHTTP(data: Data("<html>denied</html>".utf8))
    let invalid = YouTubeLiveCaptionFetcher(http: invalidHTTP)
    #expect(await captionFetchError(fetcher: invalid) == .invalidResponse)
}

private func captionFetchError(fetcher: YouTubeLiveCaptionFetcher) async -> YouTubeCaptionFetchError? {
    do {
        _ = try await fetcher.fetch(track: captionTrack)
        return nil
    } catch let error as YouTubeCaptionFetchError {
        return error
    } catch {
        return nil
    }
}
