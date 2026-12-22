import Foundation
import YouTubeKit

/// « Up next » du link player YouTube : la première recommandation de la vidéo
/// courante (endpoint `next` de www.youtube.com), convertie en item YouTube
/// standard — elle se joue par le même résolveur et enchaîne ses propres
/// recommandations. La file YouTube Music passe par `request.queue`, pas ici.
enum YouTubeUpNext {
    private static let client = YouTubeUpNextClient()

    /// La recommandation suivante, ou `nil` (échec réseau, aucune recommandation,
    /// ou la vidéo courante qui revient dans les siennes).
    static func fetch(for request: PlayRequest) async -> Item? {
        guard let videoID = request.resolvedYouTubeVideoID else { return nil }
        do {
            let items = try await client.upNext(videoID: videoID)
            guard !Task.isCancelled else { return nil }
            guard let next = items.first(where: { $0.videoID != videoID }) else { return nil }
            return YouTubeItemBridge.item(
                for: next.videoID,
                name: next.title,
                overview: next.channelName
            )
        } catch is CancellationError {
            return nil
        } catch let error as YouTubeError where error == .cancelled {
            return nil
        } catch {
            AppLog.warn("youtube", "up next failed: \(error.localizedDescription)")
            return nil
        }
    }
}
