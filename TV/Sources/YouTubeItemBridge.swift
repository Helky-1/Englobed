import Foundation
import YouTubeKit

enum YouTubeItemID {
    static let prefix = "youtube:video:"

    static func id(for videoID: YouTubeVideoID) -> String {
        prefix + videoID.rawValue
    }

    static func videoID(from itemID: String) -> YouTubeVideoID? {
        guard itemID.hasPrefix(prefix) else { return nil }
        return YouTubeVideoID(String(itemID.dropFirst(prefix.count)))
    }
}

extension MediaItem {
    var isYouTubeVideo: Bool {
        YouTubeItemID.videoID(from: id) != nil
    }

    var youtubeVideoID: YouTubeVideoID? {
        YouTubeItemID.videoID(from: id)
    }
}

/// Converts the small YouTube link-player domain into EnglobeD's existing
/// media and playback models. It deliberately does not call Stremio services.
enum YouTubeItemBridge {
    @MainActor private(set) static var lastPlayError: String?

    @MainActor private static func preferredMaximumHeight(for item: MediaItem) -> Int? {
        let settings = YouTubeLocalDataCenter.shared.settings
        let itag = item.isMusicTrack
            ? settings.youtubeMusicPreferredQualityItag
            : settings.youtubePreferredQualityItag
        guard let itag else { return nil }
        return YouTubePlaybackPolicy.maximumHeight(forItag: itag)
    }

    static func item(
        for videoID: YouTubeVideoID,
        name: String? = nil,
        overview: String? = nil,
        thumbnailURL: String? = nil,
        durationSeconds: Int? = nil
    ) -> MediaItem {
        var item = MediaItem(
            id: YouTubeItemID.id(for: videoID),
            name: name ?? videoID.rawValue,
            type: MediaKind.youtubeVideo.rawValue
        )
        item.seriesName = L("YouTube")
        item.overview = overview ?? L("YouTube video")
        item.locationType = "File"
        if let durationSeconds, durationSeconds > 0 {
            item.runTimeTicks = Int64(durationSeconds) * 10_000_000
        }
        let thumbnail = thumbnailURL ?? "https://i.ytimg.com/vi/\(videoID.rawValue)/hqdefault.jpg"
        item.imageTags = ["primary": thumbnail]
        item.backdropImageTags = [thumbnail]
        return item
    }

    static func item(for video: YouTubeUpNextItem) -> MediaItem {
        var item = item(
            for: video.videoID,
            name: video.title,
            overview: video.channelName,
            thumbnailURL: video.thumbnailURL,
            durationSeconds: video.durationSeconds
        )
        item.channelId = video.channelID
        item.channelName = video.channelName
        item.isShort = video.isShort
        return item
    }

    static func items(for videos: [YouTubeUpNextItem]) -> [Item] {
        videos.map { item(for: $0) }
    }

    /// Opens a standalone YouTube item created by the link screen or a deep link.
    @MainActor static func makePlayRequest(
        for item: MediaItem,
        startMs: Double? = nil,
        queue: [Item] = []
    ) async -> PlayRequest? {
        lastPlayError = nil
        guard let videoID = item.youtubeVideoID else {
            lastPlayError = L("This YouTube video didn't play.")
            return nil
        }
        return await makeResolvedPlayRequest(
            item: item,
            videoID: videoID,
            sourceID: item.id,
            sourceName: L("YouTube"),
            startMs: startMs,
            queue: queue
        )
    }

    /// Opens a Stremio `ytId` / YouTube `externalUrl` without retaining the Stremio
    /// item in the player. This keeps library, IntroDB and next-episode work out
    /// of YouTube playback while preserving the title as display metadata.
    @MainActor static func makePlayRequest(
        for stremioItem: MediaItem,
        videoID: YouTubeVideoID,
        sourceID: String,
        sourceName: String,
        startMs: Double?
    ) async -> PlayRequest? {
        let youtubeItem = item(
            for: videoID,
            name: stremioItem.name,
            overview: stremioItem.overview
        )
        return await makeResolvedPlayRequest(
            item: youtubeItem,
            videoID: videoID,
            sourceID: sourceID,
            sourceName: sourceName,
            startMs: startMs,
            // A Stremio next-episode queue must not leak into standalone YouTube playback.
            queue: []
        )
    }

    @MainActor private static func makeResolvedPlayRequest(
        item: MediaItem,
        videoID: YouTubeVideoID,
        sourceID: String,
        sourceName: String,
        startMs: Double?,
        queue: [Item]
    ) async -> PlayRequest? {
        let startedAt = Date()
        lastPlayError = nil
        YouTubeDiagnosticsStore.shared.record(
            stage: "click",
            videoID: videoID.rawValue,
            message: "playRequest"
        )
        await YouTubeLocalDataCenter.shared.load()
        guard YouTubeLocalDataCenter.shared.isLoaded else {
            let cause = YouTubeLocalDataCenter.shared.lastLoadError ?? L("Unknown")
            YouTubeDiagnosticsStore.shared.record(
                stage: "playback.failure",
                videoID: videoID.rawValue,
                duration: Date().timeIntervalSince(startedAt),
                message: "stage=localData error=\(cause)"
            )
            lastPlayError = L("This YouTube video didn't play.")
                + "\n" + L("Local data couldn't be loaded.")
                + "\n" + L("Error: %@", cause)
            return nil
        }
        do {
            let stream = try await YouTube.resolve(
                videoID: videoID,
                maximumHeight: preferredMaximumHeight(for: item)
            )
            YouTubeDiagnosticsStore.shared.record(
                stage: "resolution.success",
                videoID: videoID.rawValue,
                clientName: stream.clientName,
                duration: Date().timeIntervalSince(startedAt),
                message: "kind=\(stream.kind.rawValue)"
            )
            let source = MediaSource(
                id: sourceID,
                name: sourceName,
                path: stream.url.absoluteString,
                requiredHttpHeaders: stream.httpHeaders,
                isInfiniteStream: stream.isLive ? true : nil,
                extra: SourceMetadata(
                    id: sourceID,
                    name: sourceName,
                    description: item.overview ?? L("YouTube video"),
                    ytId: videoID.rawValue
                )
            )
            var request = PlayRequest(
                item: item,
                source: source,
                playSessionId: nil,
                startMs: startMs ?? item.resumeMs,
                queue: queue
            )
            request.youtubeVideoID = videoID
            request.apply(youtube: stream)
            // Un titre YouTube Music garde sa file d’attente pour le « up next » du player.
            request.isMusicPlayback = item.isMusicTrack
            return request
        } catch is CancellationError {
            return nil
        } catch let error as YouTubeError where error == .cancelled {
            return nil
        } catch {
            let cause = (error as? YouTubeError).map {
                YouTubeDiagnosticReport.playbackError($0)
            } ?? YouTubeDiagnosticsStore.redacted(String(describing: error))
            YouTubeDiagnosticsStore.shared.record(
                stage: "playback.failure",
                videoID: videoID.rawValue,
                duration: Date().timeIntervalSince(startedAt),
                message: "stage=resolution error=\(cause)"
            )
            AppLog.warn("youtube", YouTubeDiagnosticsStore.redacted("playback resolution failed: \(cause)"))
            lastPlayError = L("This YouTube video didn't play.")
                + "\n" + L("YouTube")
                + "\n" + L("Error: %@", cause)
            return nil
        }
    }
}
