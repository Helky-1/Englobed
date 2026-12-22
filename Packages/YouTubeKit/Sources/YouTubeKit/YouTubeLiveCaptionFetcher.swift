import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum YouTubeCaptionFetchError: Error, Equatable, Sendable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case responseTooLarge
}

public struct YouTubeLiveCaptionFetcher: Sendable {
    private let http: any YouTubeHTTPPerforming
    public let maximumBytes: Int

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        maximumBytes: Int = 4 * 1024 * 1024
    ) {
        self.http = http
        self.maximumBytes = maximumBytes
    }

    public func fetch(
        track: YouTubeCaptionTrack,
        headers: [String: String] = [:]
    ) async throws -> Data {
        guard maximumBytes > 0, let url = track.webVTTURL else {
            throw YouTubeCaptionFetchError.invalidURL
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        try Task.checkCancellation()
        let (data, response) = try await http.data(for: request)
        try Task.checkCancellation()
        guard let httpResponse = response as? HTTPURLResponse else {
            throw YouTubeCaptionFetchError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw YouTubeCaptionFetchError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= maximumBytes else {
            throw YouTubeCaptionFetchError.responseTooLarge
        }
        guard !data.isEmpty,
              let text = String(data: data, encoding: .utf8) else {
            throw YouTubeCaptionFetchError.invalidResponse
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("WEBVTT") || trimmed.hasPrefix("\u{FEFF}WEBVTT") else {
            throw YouTubeCaptionFetchError.invalidResponse
        }
        return data
    }
}
