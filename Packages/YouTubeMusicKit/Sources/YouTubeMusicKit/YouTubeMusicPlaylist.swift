import Foundation

public struct YouTubeMusicPlaylist: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public var songs: [MusicSong]
    public var createdAt: TimeInterval
    public var updatedAt: TimeInterval

    public init(
        id: String,
        title: String,
        songs: [MusicSong] = [],
        createdAt: TimeInterval,
        updatedAt: TimeInterval
    ) {
        self.id = id
        self.title = title
        self.songs = songs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum YouTubeMusicPlaylistPolicy: Sendable {
    public static let maximumPlaylists = 50
    public static let maximumSongsPerPlaylist = 500
    public static let maximumTitleCharacters = 120

    public static func normalizedTitle(_ title: String) -> String {
        String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumTitleCharacters))
    }

    public static func making(
        title: String,
        songs: [MusicSong] = [],
        at date: TimeInterval,
        id: String = UUID().uuidString
    ) -> YouTubeMusicPlaylist? {
        let title = normalizedTitle(title)
        guard !title.isEmpty, !id.isEmpty, UUID(uuidString: id) != nil,
              date.isFinite, date >= 0, songs.count <= maximumSongsPerPlaylist else { return nil }
        return YouTubeMusicPlaylist(
            id: id,
            title: title,
            songs: validatedSongs(songs),
            createdAt: date,
            updatedAt: date
        )
    }

    public static func appending(
        _ playlist: YouTubeMusicPlaylist,
        to playlists: [YouTubeMusicPlaylist]
    ) -> [YouTubeMusicPlaylist]? {
        guard playlists.count < maximumPlaylists,
              !playlists.contains(where: { $0.id == playlist.id }) else { return nil }
        return playlists + [playlist]
    }

    public static func adding(
        _ song: MusicSong,
        to playlistID: String,
        in playlists: [YouTubeMusicPlaylist],
        at date: TimeInterval
    ) -> [YouTubeMusicPlaylist]? {
        guard date.isFinite, date >= 0,
              let index = playlists.firstIndex(where: { $0.id == playlistID }),
              playlists[index].songs.count < maximumSongsPerPlaylist else { return nil }
        var updated = playlists
        var occurrence = song
        let existingIDs = Set(updated[index].songs.map(\.queueEntryID))
        while occurrence.queueEntryID.isEmpty || existingIDs.contains(occurrence.queueEntryID) {
            occurrence.regenerateQueueEntryID()
        }
        updated[index].songs.append(occurrence)
        updated[index].updatedAt = date
        return updated
    }

    public static func removingSong(
        queueEntryID: String,
        from playlistID: String,
        in playlists: [YouTubeMusicPlaylist],
        at date: TimeInterval
    ) -> [YouTubeMusicPlaylist]? {
        guard date.isFinite, date >= 0,
              let playlistIndex = playlists.firstIndex(where: { $0.id == playlistID }),
              let songIndex = playlists[playlistIndex].songs.firstIndex(where: { $0.queueEntryID == queueEntryID }) else {
            return nil
        }
        var updated = playlists
        updated[playlistIndex].songs.remove(at: songIndex)
        updated[playlistIndex].updatedAt = date
        return updated
    }

    public static func removingPlaylist(
        _ playlistID: String,
        from playlists: [YouTubeMusicPlaylist]
    ) -> [YouTubeMusicPlaylist] {
        playlists.filter { $0.id != playlistID }
    }

    public static func focusSongID(
        afterRemoving queueEntryID: String,
        from playlist: YouTubeMusicPlaylist
    ) -> String? {
        focusID(afterRemoving: queueEntryID, in: playlist.songs.map(\.queueEntryID))
    }

    public static func focusPlaylistID(
        afterRemoving playlistID: String,
        from playlists: [YouTubeMusicPlaylist]
    ) -> String? {
        focusID(afterRemoving: playlistID, in: playlists.map(\.id))
    }

    public static func validated(_ playlists: [YouTubeMusicPlaylist]) -> [YouTubeMusicPlaylist] {
        var seenIDs: Set<String> = []
        return playlists.prefix(maximumPlaylists).compactMap { playlist in
            let title = normalizedTitle(playlist.title)
            guard !title.isEmpty, UUID(uuidString: playlist.id) != nil,
                  !seenIDs.contains(playlist.id),
                  playlist.createdAt.isFinite, playlist.createdAt >= 0,
                  playlist.updatedAt.isFinite, playlist.updatedAt >= 0 else { return nil }
            seenIDs.insert(playlist.id)
            var copy = playlist
            copy.title = title
            copy.songs = validatedSongs(playlist.songs)
            copy.updatedAt = max(copy.createdAt, copy.updatedAt)
            return copy
        }
    }

    private static func focusID<ID: Equatable>(afterRemoving id: ID, in ids: [ID]) -> ID? {
        guard let index = ids.firstIndex(of: id) else { return ids.first }
        if index + 1 < ids.count { return ids[index + 1] }
        if index > 0 { return ids[index - 1] }
        return nil
    }

    private static func validatedSongs(_ songs: [MusicSong]) -> [MusicSong] {
        var seenIDs: Set<String> = []
        return songs.prefix(maximumSongsPerPlaylist).map { song in
            var copy = song
            while copy.queueEntryID.isEmpty || seenIDs.contains(copy.queueEntryID) {
                copy.regenerateQueueEntryID()
            }
            seenIDs.insert(copy.queueEntryID)
            return copy
        }
    }
}
