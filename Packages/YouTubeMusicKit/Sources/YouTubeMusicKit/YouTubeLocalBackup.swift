import Foundation
import YouTubeKit

struct YouTubeLocalBackup: Codable, Equatable, Sendable {
    static let currentVersion = 1
    static let maximumBytes = 200 * 1_024

    let version: Int
    var subscriptions: [Subscription]
    var playlists: [Playlist]
    var favorites: [Song]
    var watchLater: [WatchLaterEntry]

    init(
        version: Int = currentVersion,
        subscriptions: [Subscription] = [],
        playlists: [Playlist] = [],
        favorites: [Song] = [],
        watchLater: [WatchLaterEntry] = []
    ) {
        self.version = version
        self.subscriptions = subscriptions
        self.playlists = playlists
        self.favorites = favorites
        self.watchLater = watchLater
    }

    init(snapshot: YouTubeLocalSnapshot) {
        version = Self.currentVersion
        subscriptions = snapshot.subscriptions.map(Subscription.init)
        playlists = snapshot.musicPlaylists.map(Playlist.init)
        favorites = snapshot.favorites.songs.map(Song.init)
        watchLater = snapshot.watchLater.map(WatchLaterEntry.init)
    }

    func validated() throws -> YouTubeLocalBackup {
        guard version == Self.currentVersion else {
            throw YouTubeLocalDataError.unsupportedBackupVersion(version)
        }
        guard subscriptions.count <= YouTubeLocalSubscriptionPolicy.limit,
              playlists.count <= YouTubeMusicPlaylistPolicy.maximumPlaylists,
              watchLater.count <= YouTubeLocalWatchLaterPolicy.limit else {
            throw YouTubeLocalDataError.corruptLocalBackup
        }

        var channelIDs: Set<YouTubeChannelID> = []
        for subscription in subscriptions {
            let validated = try subscription.validated()
            guard channelIDs.insert(validated.channelID).inserted else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
        }

        var playlistIDs: Set<String> = []
        for playlist in playlists {
            let validated = try playlist.validated()
            guard playlistIDs.insert(validated.id).inserted else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
        }

        var favoriteIDs: Set<YouTubeVideoID> = []
        for favorite in favorites {
            let validated = try favorite.validated()
            guard favoriteIDs.insert(validated.videoID).inserted else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
        }

        var watchLaterIDs: Set<YouTubeVideoID> = []
        for entry in watchLater {
            let validated = try entry.validated()
            guard watchLaterIDs.insert(validated.videoID).inserted else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
        }
        return self
    }

    func applying(to snapshot: YouTubeLocalSnapshot) throws -> YouTubeLocalSnapshot {
        var restored = snapshot
        restored.subscriptions = try subscriptions.map { try $0.validated() }
        restored.musicPlaylists = try playlists.map { try $0.validated() }
        restored.favorites = MusicFavorites(songs: try favorites.map { try $0.validated() })
        restored.watchLater = try watchLater.map { try $0.validated() }
        return restored
    }

    struct Subscription: Codable, Equatable, Sendable {
        let channelID: String
        let title: String
        let addedAt: TimeInterval

        init(_ subscription: YouTubeLocalSubscription) {
            channelID = subscription.channelID.rawValue
            title = subscription.title
            addedAt = subscription.addedAt
        }

        func validated() throws -> YouTubeLocalSubscription {
            let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let channelID = YouTubeChannelID(channelID),
                  !trimmedTitle.isEmpty,
                  trimmedTitle == title,
                  title.count <= YouTubeLocalVideoMetadata.maximumTextLength,
                  addedAt.isFinite,
                  addedAt >= 0 else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
            return YouTubeLocalSubscription(
                channelID: channelID,
                title: title,
                addedAt: addedAt
            )
        }
    }

    struct Song: Codable, Equatable, Sendable {
        let videoID: String
        let title: String
        let queueEntryID: String

        init(_ song: MusicSong) {
            videoID = song.videoID.rawValue
            title = song.title
            queueEntryID = song.queueEntryID
        }

        init(videoID: String, title: String, queueEntryID: String) {
            self.videoID = videoID
            self.title = title
            self.queueEntryID = queueEntryID
        }

        func validated(requireQueueEntryID: Bool = false) throws -> MusicSong {
            guard let videoID = YouTubeVideoID(videoID),
                  title.count <= YouTubeLocalVideoMetadata.maximumTextLength,
                  !queueEntryID.isEmpty || !requireQueueEntryID else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
            return MusicSong(
                videoID: videoID,
                title: title,
                queueEntryID: queueEntryID
            )
        }
    }

    struct Playlist: Codable, Equatable, Sendable {
        let id: String
        let title: String
        let songs: [Song]
        let createdAt: TimeInterval
        let updatedAt: TimeInterval

        init(_ playlist: YouTubeMusicPlaylist) {
            id = playlist.id
            title = playlist.title
            songs = playlist.songs.map(Song.init)
            createdAt = playlist.createdAt
            updatedAt = playlist.updatedAt
        }

        init(
            id: String,
            title: String,
            songs: [Song],
            createdAt: TimeInterval,
            updatedAt: TimeInterval
        ) {
            self.id = id
            self.title = title
            self.songs = songs
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }

        func validated() throws -> YouTubeMusicPlaylist {
            let normalizedTitle = YouTubeMusicPlaylistPolicy.normalizedTitle(title)
            guard UUID(uuidString: id) != nil,
                  !normalizedTitle.isEmpty,
                  normalizedTitle == title,
                  songs.count <= YouTubeMusicPlaylistPolicy.maximumSongsPerPlaylist,
                  createdAt.isFinite,
                  createdAt >= 0,
                  updatedAt.isFinite,
                  updatedAt >= createdAt else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }

            var occurrenceIDs: Set<String> = []
            let validatedSongs = try songs.map { song -> MusicSong in
                let validated = try song.validated(requireQueueEntryID: true)
                guard occurrenceIDs.insert(validated.queueEntryID).inserted else {
                    throw YouTubeLocalDataError.corruptLocalBackup
                }
                return validated
            }
            return YouTubeMusicPlaylist(
                id: id,
                title: title,
                songs: validatedSongs,
                createdAt: createdAt,
                updatedAt: updatedAt
            )
        }
    }

    struct WatchLaterEntry: Codable, Equatable, Sendable {
        let videoID: String
        let title: String?
        let origin: YouTubeLocalPlaybackOrigin
        let addedAt: TimeInterval

        init(_ entry: YouTubeLocalWatchLaterEntry) {
            videoID = entry.videoID.rawValue
            title = entry.metadata.title
            origin = entry.metadata.origin
            addedAt = entry.addedAt
        }

        init(
            videoID: String,
            title: String?,
            origin: YouTubeLocalPlaybackOrigin,
            addedAt: TimeInterval
        ) {
            self.videoID = videoID
            self.title = title
            self.origin = origin
            self.addedAt = addedAt
        }

        func validated() throws -> YouTubeLocalWatchLaterEntry {
            if let title {
                let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedTitle.isEmpty,
                      trimmedTitle == title,
                      title.count <= YouTubeLocalVideoMetadata.maximumTextLength else {
                    throw YouTubeLocalDataError.corruptLocalBackup
                }
            }
            guard let videoID = YouTubeVideoID(videoID),
                  addedAt.isFinite,
                  addedAt >= 0 else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
            return YouTubeLocalWatchLaterEntry(
                metadata: YouTubeLocalVideoMetadata(
                    videoID: videoID,
                    title: title,
                    origin: origin
                ),
                addedAt: addedAt
            )
        }
    }
}
