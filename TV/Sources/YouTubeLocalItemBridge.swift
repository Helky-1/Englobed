import Foundation
import YouTubeKit
import YouTubeMusicKit

enum YouTubeLocalItemBridge {
    static func metadata(for item: Item) -> YouTubeLocalVideoMetadata? {
        guard let videoID = item.youtubeVideoID else { return nil }
        let song = item.musicSong
        let artists = song?.artistsText ?? ""
        let channelName = !artists.isEmpty
            ? artists
            : item.channelName ?? item.overview
        let channelID = item.channelId.flatMap(YouTubeChannelID.init)
            ?? song?.artistBrowseIDs.compactMap(YouTubeChannelID.init).first
        let duration = song?.durationSeconds ?? item.runTimeTicks.flatMap { ticks in
            ticks > 0 ? Int(ticks / 10_000_000) : nil
        }
        return YouTubeLocalVideoMetadata(
            videoID: videoID,
            title: song?.title ?? item.name,
            channelName: channelName,
            channelID: channelID,
            thumbnailURL: song?.thumbnailURL ?? item.imageTags?["primary"],
            durationSeconds: duration,
            origin: item.isMusicTrack ? .music : .youtube,
            isShort: item.isShort
        )
    }

    static func song(
        for metadata: YouTubeLocalVideoMetadata,
        queueEntryID: String? = nil
    ) -> MusicSong? {
        guard metadata.origin == .music else { return nil }
        return MusicSong(
            videoID: metadata.videoID,
            title: metadata.title ?? metadata.videoID.rawValue,
            artists: metadata.channelName.map { [$0] } ?? [],
            artistBrowseIDs: metadata.channelID.map { [$0.rawValue] } ?? [],
            durationSeconds: metadata.durationSeconds,
            thumbnailURL: metadata.thumbnailURL,
            queueEntryID: queueEntryID
        )
    }

    static func item(for metadata: YouTubeLocalVideoMetadata) -> Item {
        let title = metadata.title ?? metadata.videoID.rawValue
        if let song = song(for: metadata) {
            var item = MusicItemBridge.item(for: song)
            item.isShort = metadata.isShort
            return item
        }
        var item = YouTubeItemBridge.item(
            for: metadata.videoID,
            name: title,
            overview: metadata.channelName,
            thumbnailURL: metadata.thumbnailURL,
            durationSeconds: metadata.durationSeconds
        )
        item.channelId = metadata.channelID?.rawValue
        item.channelName = metadata.channelName
        item.isShort = metadata.isShort
        return item
    }
}
