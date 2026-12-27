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

    public mutating func recordPlayback(
        metadata: YouTubeLocalVideoMetadata,
        at date: TimeInterval
    ) {
        history = YouTubeLocalHistoryPolicy.recording(metadata: metadata, at: date, in: history)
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
        history = YouTubeLocalHistoryPolicy.updatingProgress(value, for: videoID, in: history)
    }

    public mutating func clearProgress(for videoID: YouTubeVideoID) {
        progress.removeValue(forKey: videoID.rawValue)
        history = YouTubeLocalHistoryPolicy.updatingProgress(nil, for: videoID, in: history)
    }

    public mutating func clearAllProgress() {
        progress = [:]
        history = history.map { entry in
            YouTubeLocalHistoryEntry(
                metadata: entry.metadata,
                firstPlayedAt: entry.firstPlayedAt,
                lastPlayedAt: entry.lastPlayedAt
            )
        }
    }

    public mutating func clearMusicStatisticsSources() {
        history.removeAll { $0.metadata.origin == .music }
        favorites = MusicFavorites()
    }

    public mutating func toggle(favorite song: MusicSong) {
        favorites.toggle(song)
    }

    public mutating func toggle(subscription: YouTubeLocalSubscription) {
        if YouTubeLocalSubscriptionPolicy.contains(subscription.channelID, in: subscriptions) {
            subscriptions = YouTubeLocalSubscriptionPolicy.removing(
                subscription.channelID,
                from: subscriptions
            )
        } else {
            subscriptions = YouTubeLocalSubscriptionPolicy.adding(
                subscription,
                to: subscriptions
            ).entries
        }
    }

    public mutating func toggleWatchLater(
        metadata: YouTubeLocalVideoMetadata,
        at date: TimeInterval
    ) {
        if YouTubeLocalWatchLaterPolicy.contains(metadata.videoID, in: watchLater) {
            watchLater = YouTubeLocalWatchLaterPolicy.removing(metadata.videoID, from: watchLater)
        } else {
            watchLater = YouTubeLocalWatchLaterPolicy.adding(metadata: metadata, at: date, to: watchLater)
        }
    }

    public mutating func removeWatchLater(_ videoID: YouTubeVideoID) {
        watchLater = YouTubeLocalWatchLaterPolicy.removing(videoID, from: watchLater)
    }

    public mutating func remember(search query: String) {
        searchHistory = YouTubeLocalSearchHistory.remembering(query, in: searchHistory)
    }

    public mutating func save(musicQueue queue: YouTubeMusicQueueSnapshot) {
        musicQueue = queue
    }

    public mutating func apply(settings newValue: YouTubeLocalSettings) {
        settings = newValue.clamped()
    }
}
