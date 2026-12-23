import Foundation
import YouTubeKit

enum YouTubeDetails {
    static func fetch(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails {
        try await YouTube.details(videoID: videoID)
    }
}
