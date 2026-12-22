import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct YouTubeOEmbedMetadata: Equatable, Sendable {
    public let videoID: YouTubeVideoID
    public let title: String
    public let authorName: String?
    public let thumbnailURL: String?
    public let durationSeconds: Int?

    public init(
        videoID: YouTubeVideoID,
        title: String,
        authorName: String? = nil,
        thumbnailURL: String? = nil,
        durationSeconds: Int? = nil
    ) {
        self.videoID = videoID
        self.title = title
        self.authorName = authorName
        self.thumbnailURL = thumbnailURL
        self.durationSeconds = durationSeconds
    }
}

public final class YouTubeOEmbedClient: Sendable {
    public static let endpoint = "https://www.youtube.com/oembed"

    private let http: any YouTubeHTTPPerforming

    public init(http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP()) {
        self.http = http
    }

    public func metadata(for videoID: YouTubeVideoID) async throws -> YouTubeOEmbedMetadata {
        guard var components = URLComponents(string: Self.endpoint) else {
            throw YouTubeError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "url", value: videoID.watchURL.absoluteString),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url else { throw YouTubeError.invalidResponse }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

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
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let answer = object as? [String: Any],
              let title = answer["title"] as? String,
              !title.isEmpty else {
            throw YouTubeError.invalidResponse
        }

        return YouTubeOEmbedMetadata(
            videoID: videoID,
            title: title,
            authorName: answer["author_name"] as? String,
            thumbnailURL: answer["thumbnail_url"] as? String
        )
    }
}
