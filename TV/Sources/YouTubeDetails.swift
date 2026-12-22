import Foundation
import YouTubeKit

enum YouTubeDetails {
    static func fetch(videoID: YouTubeVideoID) async -> YouTubeVideoDetails? {
        do {
            let details = try await YouTube.details(videoID: videoID)
            guard !Task.isCancelled else { return nil }
            return details
        } catch is CancellationError {
            return nil
        } catch let error as YouTubeError where error == .cancelled {
            return nil
        } catch {
            AppLog.warn("youtube", "details failed: \(error.localizedDescription)")
            return nil
        }
    }
}
