import Foundation
import YouTubeKit

extension YouTubeLocalSnapshot {
    public mutating func remember(recent videoID: YouTubeVideoID) {
        recents = YouTubeRecents.remembering(
            videoID,
            in: recents.map(\.rawValue),
            limit: settings.youtubeMaxRecents
        )
    }

    public mutating func record(
        progress value: YouTubeProgress,
        for videoID: YouTubeVideoID
    ) {
        if value.updatedAt.isFinite,
           value.updatedAt >= 0,
           YouTubeProgressPolicy.resumeMs(for: value) != nil {
            progress[videoID.rawValue] = value
        } else {
            progress.removeValue(forKey: videoID.rawValue)
        }
        progress = YouTubeProgressPolicy.evictingOldest(
            progress,
            limit: Self.progressLimit
        )
    }

    public mutating func toggle(favorite song: MusicSong) {
        favorites.toggle(song)
    }

    public mutating func save(musicQueue queue: YouTubeMusicQueueSnapshot) {
        musicQueue = queue
    }

    public mutating func apply(settings newValue: YouTubeLocalSettings) {
        settings = newValue.clamped()
    }
}
