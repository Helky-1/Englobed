import Foundation
import YouTubeKit

/// Shared access to the YouTubeKit resolver for full-screen playback and inline trailers.
/// Client profiles and InnerTube details stay inside YouTubeKit; this type only adapts
/// the result to the app's existing trailer call sites.
enum YouTube {
    struct Stream {
        let url: String
        let originalLanguage: String?
        let httpHeaders: [String: String]
    }

    private static let resolver: any YouTubeResolving = YouTubeResolver()

    static func resolve(videoID: YouTubeVideoID) async throws -> YouTubeStream {
        try await resolve(videoID: videoID, itag: nil)
    }

    static func resolve(videoID: YouTubeVideoID, itag: Int?) async throws -> YouTubeStream {
        try await resolver.resolve(videoID: videoID, itag: itag)
    }

    static func details(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails {
        try await resolver.details(videoID: videoID)
    }

    /// Optional adapter for trailer UI. Full-screen playback uses the throwing overload
    /// above so PlayFlow can present a resolution error instead of silently doing nothing.
    static func resolve(_ videoId: String) async -> Stream? {
        guard let videoID = YouTubeVideoID(videoId) else { return nil }
        do {
            let stream = try await resolve(videoID: videoID)
            return Stream(
                url: stream.url.absoluteString,
                originalLanguage: stream.originalLanguage,
                httpHeaders: stream.httpHeaders
            )
        } catch is CancellationError {
            return nil
        } catch let error as YouTubeError where error == .cancelled {
            return nil
        } catch {
            AppLog.warn("youtube", "\(error.localizedDescription)")
            return nil
        }
    }
}
