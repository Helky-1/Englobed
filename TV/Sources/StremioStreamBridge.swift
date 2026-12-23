import Foundation
import StremioKit
import YouTubeKit

extension StreamOption {
    private var sourceName: String {
        "\(addonName) · \(stream.displayLabel)"
    }

    /// Adapte un stream Stremio direct vers `MediaSource` pour le player / Versions.
    /// YouTube deliberately has no direct `path`: it must go through `makePlayRequest`.
    func asMediaSource() -> MediaSource {
        let path = stream.hasYouTubeReference ? nil : stream.playbackURL
        var source = MediaSource(
            id: id,
            name: sourceName,
            path: path,
            requiredHttpHeaders: stream.requestHeaders.isEmpty ? nil : stream.requestHeaders,
            mediaStreams: nil,
            extra: SourceMetadata(
                id: id,
                name: sourceName,
                description: stream.description ?? stream.title,
                ytId: stream.youtubeVideoID?.rawValue ?? stream.ytId,
                bingeGroup: stream.behaviorHints?.bingeGroup,
                filename: stream.behaviorHints?.filename
            )
        )
        if stream.isTorrentOnly || path == nil {
            source.path = nil
            if stream.isTorrentOnly, var ext = source.extra {
                ext.description = L("Torrent : non lisible sur Apple TV")
                source.extra = ext
            }
        }
        return source
    }

    var isPlayableOnTV: Bool {
        if stream.hasYouTubeReference {
            return stream.youtubeVideoID != nil
        }
        return stream.isHTTPPlayable
    }

    /// Creates either a direct request or resolves a YouTube reference first.
    /// A YouTube request carries a dedicated item, never the originating Stremio item.
    @MainActor func makePlayRequest(
        for item: Item,
        startMs: Double?,
        queue: [Item] = []
    ) async -> PlayRequest? {
        guard isPlayableOnTV else { return nil }
        if stream.hasYouTubeReference {
            guard let videoID = stream.youtubeVideoID else { return nil }
            return await YouTubeItemBridge.makePlayRequest(
                for: item,
                videoID: videoID,
                sourceID: id,
                sourceName: sourceName,
                startMs: startMs
            )
        }
        return PlayRequest(
            item: item,
            source: asMediaSource(),
            playSessionId: nil,
            startMs: startMs,
            queue: queue
        )
    }
}
