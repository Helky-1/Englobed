import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public final class YouTubeSearchSuggestionClient: Sendable {
    private let http: any YouTubeHTTPPerforming
    private let endpoint: URL?

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        endpoint: URL? = nil
    ) {
        self.http = http
        self.endpoint = endpoint ?? URL(string: "https://suggestqueries.google.com/complete/search")
    }

    public func suggestions(for query: String, limit: Int = 8) async throws -> [String] {
        guard let normalized = YouTubeSearchQuery.normalized(query), let endpoint else { return [] }
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw YouTubeError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "client", value: "youtube"),
            URLQueryItem(name: "ds", value: "yt"),
            URLQueryItem(name: "q", value: normalized),
        ]
        guard let url = components.url else { throw YouTubeError.invalidResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch is CancellationError {
            throw YouTubeError.cancelled
        } catch let error as YouTubeError where error == .cancelled {
            throw error
        } catch {
            throw YouTubeError.transport
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw YouTubeError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw YouTubeError.httpStatus(httpResponse.statusCode)
        }
        return try YouTubeSearchSuggestionParser.suggestions(from: data, limit: limit)
    }
}
