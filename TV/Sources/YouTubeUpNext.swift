import Foundation
import YouTubeKit

enum YouTubeUpNext {
    private static let client = YouTubeUpNextClient(
        localeProvider: appYouTubeInnerTubeLocaleProvider
    )
    private static let limit = 5

    static func fetch(for request: PlayRequest) async -> [Item] {
        guard let videoID = request.resolvedYouTubeVideoID else { return [] }
        return await fetch(videoID: videoID)
    }

    static func fetch(videoID: YouTubeVideoID) async -> [Item] {
        do {
            let items = try await client.upNext(videoID: videoID, limit: Self.limit)
            guard !Task.isCancelled else { return [] }
            return YouTubeItemBridge.items(for: items)
        } catch is CancellationError {
            return []
        } catch let error as YouTubeError where error == .cancelled {
            return []
        } catch {
            AppLog.warn("youtube", "up next failed: \(error.localizedDescription)")
            return []
        }
    }
}
