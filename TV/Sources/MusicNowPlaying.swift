import AetherEngineFeatures
import Foundation
import MediaPlayer
import UIKit
import YouTubeKit

@MainActor
enum MusicNowPlaying {
    private static var artworkTask: Task<Void, Never>?
    private static var generation: UInt64 = 0

    static func prepare(
        engine: AetherEngine,
        item: Item,
        backgroundAudioEnabled: Bool
    ) {
        artworkTask?.cancel()
        artworkTask = nil
        generation &+= 1
        let ticket = generation
        engine.setNowPlayingTrackCommands(next: nil, previous: nil)
        engine.setAudioNowPlayingInfo([:])
        engine.ownsAudioNowPlaying = item.isMusicTrack
        engine.backgroundPlaybackEnabled = YouTubeMusicPlaybackPolicy.backgroundAudioEnabled(
            isMusicPlayback: item.isMusicTrack,
            isEnabled: backgroundAudioEnabled
        )
        guard item.isMusicTrack else { return }
        var info = metadata(for: item)
        engine.setAudioNowPlayingInfo(info)
        guard let url = ArtURL.still(item, height: 512) else { return }
        artworkTask = Task { @MainActor in
            let image = await ImageMemoryCache.load(url, maxPixelSize: 512)
            guard ticket == generation, !Task.isCancelled, let image else { return }
            info[MPMediaItemPropertyArtwork] = artwork(for: image)
            engine.setAudioNowPlayingInfo(info)
        }
    }

    static func reset(engine: AetherEngine) {
        artworkTask?.cancel()
        artworkTask = nil
        generation &+= 1
        engine.ownsAudioNowPlaying = false
        engine.backgroundPlaybackEnabled = false
        engine.setNowPlayingTrackCommands(next: nil, previous: nil)
        engine.setAudioNowPlayingInfo([:])
    }

    static func updateCommands(engine: AetherEngine, request: PlayRequest) {
        guard request.isMusicPlayback else {
            engine.setNowPlayingTrackCommands(next: nil, previous: nil)
            return
        }
        let next = request.queue.first { $0.playable && $0.locationType != "Virtual" }
        let previous = request.youTubeQueueHistory.first { $0.playable && $0.locationType != "Virtual" }
        engine.setNowPlayingTrackCommands(
            next: command(for: next, requestID: request.id, kind: .next),
            previous: command(for: previous, requestID: request.id, kind: .previous)
        )
    }

    private static func command(
        for item: Item?,
        requestID: UUID,
        kind: YouTubeQueueCommand.Kind
    ) -> (@MainActor () -> Void)? {
        guard let item else { return nil }
        return {
            YouTubeQueueCommand.postMusic(item: item, requestID: requestID, kind: kind)
        }
    }

    private static func metadata(for item: Item) -> [String: Any] {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.displayTitle.isEmpty ? L("YouTube Music") : item.displayTitle,
        ]
        if let artist = item.seriesName, !artist.isEmpty {
            info[MPMediaItemPropertyArtist] = artist
        } else {
            info[MPMediaItemPropertyArtist] = L("YouTube Music")
        }
        if let album = item.overview, !album.isEmpty {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        return info
    }

    private static func artwork(for image: UIImage) -> MPMediaItemArtwork {
        let box = ArtworkImage(image: image)
        return MPMediaItemArtwork(boundsSize: image.size) { _ in box.image }
    }
}

private struct ArtworkImage: @unchecked Sendable {
    let image: UIImage
}
