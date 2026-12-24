import Foundation
import YouTubeKit

enum YouTubePlayChoice {
    @MainActor
    static func make(for item: Item, startMs: Double?) -> VersionChoice? {
        guard let videoID = item.youtubeVideoID else { return nil }
        var choice = VersionChoice(
            item: item,
            startMs: startMs ?? YouTubeProgressStore.resumeMs(for: videoID),
            mode: .straight
        )
        choice.rememberYouTubeRecent = true
        choice.recordYouTubeHistory = true
        return choice
    }
}
