import Foundation
import YouTubeKit

public enum YouTubeLocalContentFilterPolicy: Sendable {
    public static let hiddenVideoLimit = 500

    public static func validated(
        _ filters: YouTubeLocalContentFilters
    ) -> YouTubeLocalContentFilters {
        var seen: Set<YouTubeVideoID> = []
        let videos = filters.hiddenVideos.compactMap { $0.validated() }.filter { entry in
            seen.insert(entry.metadata.videoID).inserted
        }
        return YouTubeLocalContentFilters(
            hiddenVideos: Array(videos.prefix(hiddenVideoLimit)),
            hiddenChannels: YouTubeLocalSubscriptionPolicy.validated(filters.hiddenChannels),
            hidesShorts: filters.hidesShorts
        )
    }

    public static func hiding(
        video metadata: YouTubeLocalVideoMetadata,
        at date: TimeInterval,
        in filters: YouTubeLocalContentFilters
    ) -> (filters: YouTubeLocalContentFilters, added: Bool) {
        var current = validated(filters)
        guard let entry = YouTubeLocalHiddenVideo(metadata: metadata, addedAt: date).validated() else {
            return (current, false)
        }
        guard !current.hiddenVideos.contains(where: {
            $0.metadata.videoID == entry.metadata.videoID
        }) else { return (current, false) }
        guard current.hiddenVideos.count < hiddenVideoLimit else { return (current, false) }
        current.hiddenVideos.append(entry)
        return (current, true)
    }

    public static func hiding(
        channel: YouTubeLocalSubscription,
        in filters: YouTubeLocalContentFilters
    ) -> (filters: YouTubeLocalContentFilters, added: Bool) {
        var current = validated(filters)
        let result = YouTubeLocalSubscriptionPolicy.adding(
            channel,
            to: current.hiddenChannels
        )
        current.hiddenChannels = result.entries
        return (current, result.added)
    }

    public static func removing(
        video videoID: YouTubeVideoID,
        from filters: YouTubeLocalContentFilters
    ) -> YouTubeLocalContentFilters {
        var current = validated(filters)
        current.hiddenVideos.removeAll { $0.metadata.videoID == videoID }
        return current
    }

    public static func removing(
        channel channelID: YouTubeChannelID,
        from filters: YouTubeLocalContentFilters
    ) -> YouTubeLocalContentFilters {
        var current = validated(filters)
        current.hiddenChannels = YouTubeLocalSubscriptionPolicy.removing(
            channelID,
            from: current.hiddenChannels
        )
        return current
    }

    public static func visible(
        _ videos: [YouTubeUpNextItem],
        filters: YouTubeLocalContentFilters
    ) -> [YouTubeUpNextItem] {
        let current = validated(filters)
        return videos.filter { video in
            current.allows(
                videoID: video.videoID,
                channelID: video.channelID.flatMap(YouTubeChannelID.init),
                isShort: video.isShort
            )
        }
    }

    public static func visible(
        _ items: [YouTubeDiscoveryItem],
        filters: YouTubeLocalContentFilters
    ) -> [YouTubeDiscoveryItem] {
        let current = validated(filters)
        return items.filter { item in
            switch item {
            case .video(let video):
                return current.allows(
                    videoID: video.videoID,
                    channelID: video.channelID.flatMap(YouTubeChannelID.init),
                    isShort: video.isShort
                )
            case .channel(let collection):
                guard let channelID = YouTubeChannelID(collection.id)
                    ?? YouTubeChannelID(collection.browseID) else { return true }
                return current.allows(channelID: channelID)
            case .playlist:
                return true
            }
        }
    }

    public static func visible(
        _ page: YouTubeDiscoveryPage,
        filters: YouTubeLocalContentFilters
    ) -> YouTubeDiscoveryPage {
        YouTubeDiscoveryPage(
            shelves: page.shelves.map { shelf in
                YouTubeDiscoveryShelf(
                    id: shelf.id,
                    title: shelf.title,
                    items: visible(shelf.items, filters: filters)
                )
            },
            nextContinuation: page.nextContinuation,
            source: page.source,
            isPersonalizationLimited: page.isPersonalizationLimited
        )
    }

    public static func visible(
        _ page: YouTubeCollectionPage,
        filters: YouTubeLocalContentFilters
    ) -> YouTubeCollectionPage {
        YouTubeCollectionPage(
            id: page.id,
            title: page.title,
            subtitle: page.subtitle,
            thumbnailURL: page.thumbnailURL,
            items: visible(page.items, filters: filters),
            nextContinuation: page.nextContinuation
        )
    }

    public static func visible<T>(
        _ entries: [T],
        filters: YouTubeLocalContentFilters,
        metadata: (T) -> YouTubeLocalVideoMetadata
    ) -> [T] {
        let current = validated(filters)
        return entries.filter { entry in
            let value = metadata(entry)
            return current.allows(
                videoID: value.videoID,
                channelID: value.channelID,
                isShort: value.isShort
            )
        }
    }

    public static func visible(
        channels: [YouTubeLocalSubscription],
        filters: YouTubeLocalContentFilters
    ) -> [YouTubeLocalSubscription] {
        let current = validated(filters)
        return channels.filter { current.allows(channelID: $0.channelID) }
    }
}
