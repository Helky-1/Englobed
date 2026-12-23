import Foundation
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Clé d'environnement : joue un titre musical et sa file d'attente via le
/// PlayFlow existant (le Shell pose la closure, comme `playItem`).
private struct PlayMusicKey: EnvironmentKey {
    static let defaultValue: (Item, [Item]) -> Void = { _, _ in }
}

extension EnvironmentValues {
    var playMusic: (Item, [Item]) -> Void {
        get { self[PlayMusicKey.self] }
        set { self[PlayMusicKey.self] = newValue }
    }
}

/// Convertit le domaine YouTube Music en modèles média / lecture d'EnglobeD.
///
/// Un titre musical garde un id `youtube:video:` : la résolution du flux, le retry
/// et le player plein écran sont ceux du link player YouTube, sans duplication.
/// Le type `MusicTrack` le distingue pour la file d'attente (« up next ») et l'UI.
enum MusicItemBridge {

    static func item(for song: MusicSong) -> MediaItem {
        var item = MediaItem(
            id: YouTubeItemID.id(for: song.videoID),
            name: song.title,
            type: MediaKind.musicTrack.rawValue
        )
        item.musicSong = song
        item.seriesName = song.artistsText.isEmpty ? L("YouTube Music") : song.artistsText
        item.overview = song.album
        item.locationType = "File"
        if let duration = song.durationSeconds, duration > 0 {
            item.runTimeTicks = Int64(duration) * 10_000_000
        }
        if let thumbnail = song.thumbnailURL {
            item.imageTags = ["primary": thumbnail]
            item.backdropImageTags = [thumbnail]
        }
        return item
    }

    static func items(for songs: [MusicSong]) -> [Item] {
        songs.map { item(for: $0) }
    }

    static func queueIdentity(for item: Item) -> String {
        item.musicSong?.queueEntryID ?? item.id
    }

    static func queueSnapshot(
        current: Item,
        upNext: [Item],
        history: [Item],
        originalQueueIDs: [String]? = nil
    ) -> YouTubeMusicQueueSnapshot? {
        guard let currentSong = current.musicSong else { return nil }
        let upcomingSongs = upNext.compactMap(\.musicSong)
        let historySongs = history.compactMap(\.musicSong)
        guard upcomingSongs.count == upNext.count, historySongs.count == history.count else {
            return nil
        }
        return YouTubeMusicQueueSnapshot(
            current: currentSong,
            upNext: upcomingSongs,
            history: historySongs,
            originalQueueIDs: originalQueueIDs
        )
    }

    static func restoredItems(
        for queue: YouTubeMusicQueueSnapshot
    ) -> (current: Item?, upNext: [Item], history: [Item]) {
        (
            current: queue.current.map { item(for: $0) },
            upNext: items(for: queue.upNext),
            history: items(for: queue.history)
        )
    }
}
