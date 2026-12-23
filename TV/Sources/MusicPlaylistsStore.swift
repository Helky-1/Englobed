import Foundation
import Observation
import YouTubeMusicKit

@Observable
@MainActor
final class MusicPlaylistsStore {
    static let shared = MusicPlaylistsStore()

    private let center: YouTubeLocalDataCenter

    var playlists: [YouTubeMusicPlaylist] {
        center.musicPlaylists
    }

    init(center: YouTubeLocalDataCenter = .shared) {
        self.center = center
    }

    func load() async {
        await center.load()
    }

    func playlist(id: String) -> YouTubeMusicPlaylist? {
        playlists.first { $0.id == id }
    }

    func create(title: String, songs: [MusicSong] = []) async -> Bool {
        await center.load()
        let date = Date.now.timeIntervalSince1970
        guard let playlist = YouTubeMusicPlaylistPolicy.making(title: title, songs: songs, at: date),
              let expected = YouTubeMusicPlaylistPolicy.appending(playlist, to: playlists) else { return false }
        let write = center.update { snapshot in
            if let updated = YouTubeMusicPlaylistPolicy.appending(playlist, to: snapshot.musicPlaylists) {
                snapshot.musicPlaylists = updated
            }
        }
        await write.value
        return !center.lastOperationFailed && playlists == expected
    }

    func add(_ song: MusicSong, to playlistID: String) async -> Bool {
        await center.load()
        let date = Date.now.timeIntervalSince1970
        let baseline = playlists
        guard let expected = YouTubeMusicPlaylistPolicy.adding(song, to: playlistID, in: baseline, at: date) else {
            return false
        }
        let write = center.update { snapshot in
            if snapshot.musicPlaylists == baseline {
                snapshot.musicPlaylists = expected
            } else if let updated = YouTubeMusicPlaylistPolicy.adding(
                song,
                to: playlistID,
                in: snapshot.musicPlaylists,
                at: date
            ) {
                snapshot.musicPlaylists = updated
            }
        }
        await write.value
        return !center.lastOperationFailed && playlists == expected
    }

    func remove(queueEntryID: String, from playlistID: String) async -> Bool {
        await center.load()
        let date = Date.now.timeIntervalSince1970
        guard let expected = YouTubeMusicPlaylistPolicy.removingSong(
            queueEntryID: queueEntryID,
            from: playlistID,
            in: playlists,
            at: date
        ) else { return false }
        let write = center.update { snapshot in
            if let updated = YouTubeMusicPlaylistPolicy.removingSong(
                queueEntryID: queueEntryID,
                from: playlistID,
                in: snapshot.musicPlaylists,
                at: date
            ) {
                snapshot.musicPlaylists = updated
            }
        }
        await write.value
        return !center.lastOperationFailed && playlists == expected
    }

    func delete(_ playlistID: String) async -> Bool {
        await center.load()
        guard playlists.contains(where: { $0.id == playlistID }) else { return false }
        let expected = YouTubeMusicPlaylistPolicy.removingPlaylist(playlistID, from: playlists)
        let write = center.update { snapshot in
            snapshot.musicPlaylists = YouTubeMusicPlaylistPolicy.removingPlaylist(
                playlistID,
                from: snapshot.musicPlaylists
            )
        }
        await write.value
        return !center.lastOperationFailed && playlists == expected
    }
}
