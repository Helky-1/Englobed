import Foundation
import YouTubeKit

public struct YouTubeLocalSnapshot: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 9
    public static let progressLimit = 50
    public static let maximumPersistedQueueCount = 1_000
    public static let maximumSnapshotBytes = 2 * 1_024 * 1_024

    public var schemaVersion: Int
    public var settings: YouTubeLocalSettings
    public var recents: [YouTubeVideoID]
    public var progress: [String: YouTubeProgress]
    public var favorites: MusicFavorites
    public var musicQueue: YouTubeMusicQueueSnapshot
    public var musicPlaylists: [YouTubeMusicPlaylist]
    public var savedCollections: [YouTubeMusicSavedCollection]
    public var subscriptions: [YouTubeLocalSubscription]
    public var history: [YouTubeLocalHistoryEntry]
    public var watchLater: [YouTubeLocalWatchLaterEntry]
    public var searchHistory: [String]
    public var playbackPreferences: YouTubeLocalPlaybackPreferences
    public var contentFilters: YouTubeLocalContentFilters

    public init(
        schemaVersion: Int = YouTubeLocalSnapshot.currentSchemaVersion,
        settings: YouTubeLocalSettings = YouTubeLocalSettings(),
        recents: [YouTubeVideoID] = [],
        progress: [String: YouTubeProgress] = [:],
        favorites: MusicFavorites = MusicFavorites(),
        musicQueue: YouTubeMusicQueueSnapshot = .empty,
        musicPlaylists: [YouTubeMusicPlaylist] = [],
        savedCollections: [YouTubeMusicSavedCollection] = [],
        subscriptions: [YouTubeLocalSubscription] = [],
        history: [YouTubeLocalHistoryEntry] = [],
        watchLater: [YouTubeLocalWatchLaterEntry] = [],
        searchHistory: [String] = [],
        playbackPreferences: YouTubeLocalPlaybackPreferences = YouTubeLocalPlaybackPreferences(),
        contentFilters: YouTubeLocalContentFilters = .empty
    ) {
        self.schemaVersion = schemaVersion
        self.settings = settings
        self.recents = recents
        self.progress = progress
        self.favorites = favorites
        self.musicQueue = musicQueue
        self.musicPlaylists = musicPlaylists
        self.savedCollections = savedCollections
        self.subscriptions = subscriptions
        self.history = history
        self.watchLater = watchLater
        self.searchHistory = searchHistory
        self.playbackPreferences = playbackPreferences
        self.contentFilters = contentFilters
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        settings = try container.decode(YouTubeLocalSettings.self, forKey: .settings)
        recents = try container.decode([YouTubeVideoID].self, forKey: .recents)
        progress = try container.decode([String: YouTubeProgress].self, forKey: .progress)
        favorites = try container.decode(MusicFavorites.self, forKey: .favorites)
        musicQueue = try container.decode(YouTubeMusicQueueSnapshot.self, forKey: .musicQueue)
        if schemaVersion >= 6 {
            musicPlaylists = try container.decodeIfPresent([YouTubeMusicPlaylist].self, forKey: .musicPlaylists) ?? []
        } else {
            musicPlaylists = []
        }
        if schemaVersion >= 9 {
            savedCollections = try container.decodeIfPresent(
                [YouTubeMusicSavedCollection].self,
                forKey: .savedCollections
            ) ?? []
        } else {
            savedCollections = []
        }
        subscriptions = try container.decodeIfPresent([YouTubeLocalSubscription].self, forKey: .subscriptions) ?? []
        history = try container.decodeIfPresent([YouTubeLocalHistoryEntry].self, forKey: .history) ?? []
        watchLater = try container.decodeIfPresent([YouTubeLocalWatchLaterEntry].self, forKey: .watchLater) ?? []
        searchHistory = try container.decodeIfPresent([String].self, forKey: .searchHistory) ?? []
        if schemaVersion >= 3 {
            playbackPreferences = try container.decodeIfPresent(
                YouTubeLocalPlaybackPreferences.self,
                forKey: .playbackPreferences
            ) ?? YouTubeLocalPlaybackPreferences()
        } else {
            playbackPreferences = YouTubeLocalPlaybackPreferences()
        }
        if schemaVersion >= 8 {
            contentFilters = try container.decodeIfPresent(
                YouTubeLocalContentFilters.self,
                forKey: .contentFilters
            ) ?? .empty
        } else {
            contentFilters = .empty
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(settings, forKey: .settings)
        try container.encode(recents, forKey: .recents)
        try container.encode(progress, forKey: .progress)
        try container.encode(favorites, forKey: .favorites)
        try container.encode(musicQueue, forKey: .musicQueue)
        if schemaVersion >= 6 {
            try container.encode(musicPlaylists, forKey: .musicPlaylists)
        }
        if schemaVersion >= 9 {
            try container.encode(savedCollections, forKey: .savedCollections)
        }
        if schemaVersion >= 2 {
            try container.encode(subscriptions, forKey: .subscriptions)
            try container.encode(history, forKey: .history)
            try container.encode(watchLater, forKey: .watchLater)
            try container.encode(searchHistory, forKey: .searchHistory)
        }
        if schemaVersion >= 3 {
            try container.encode(playbackPreferences, forKey: .playbackPreferences)
        }
        if schemaVersion >= 8 {
            try container.encode(contentFilters, forKey: .contentFilters)
        }
    }

    public func validated() throws -> YouTubeLocalSnapshot {
        guard (1...Self.currentSchemaVersion).contains(schemaVersion) else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(schemaVersion)
        }
        try settings.validate()
        try playbackPreferences.validate()

        var copy = self
        if copy.schemaVersion == 1 {
            copy.migrateToSchema2()
        }
        if copy.schemaVersion == 2 {
            copy.migrateToSchema3()
        }
        if copy.schemaVersion == 3 {
            copy.migrateToSchema4()
        }
        if copy.schemaVersion == 4 {
            copy.migrateToSchema5()
        }
        if copy.schemaVersion == 5 {
            copy.migrateToSchema6()
        }
        if copy.schemaVersion == 6 {
            copy.migrateToSchema7()
        }
        if copy.schemaVersion == 7 {
            copy.migrateToSchema8()
        }
        if copy.schemaVersion == 8 {
            copy.migrateToSchema9()
        }
        copy.schemaVersion = Self.currentSchemaVersion
        copy.recents = YouTubeRecents.validatedIDs(
            from: copy.recents.map(\.rawValue),
            limit: copy.settings.youtubeMaxRecents
        )

        var validProgress: [String: YouTubeProgress] = [:]
        for key in copy.progress.keys.sorted() {
            guard let videoID = YouTubeVideoID(key),
                  validProgress[videoID.rawValue] == nil,
                  let value = copy.progress[key],
                  value.updatedAt.isFinite,
                  value.updatedAt >= 0,
                  YouTubeProgressPolicy.resumeMs(for: value) != nil else {
                continue
            }
            validProgress[videoID.rawValue] = value
        }
        copy.progress = YouTubeProgressPolicy.evictingOldest(
            validProgress,
            limit: Self.progressLimit
        )
        copy.favorites = MusicFavorites(songs: copy.favorites.songs)

        copy.musicQueue = validatedQueue(
            copy.musicQueue,
            historyLimit: copy.settings.youtubeMusicMaxHistory
        )
        copy.musicPlaylists = YouTubeMusicPlaylistPolicy.validated(copy.musicPlaylists)
        copy.savedCollections = YouTubeMusicSavedCollectionPolicy.validated(copy.savedCollections)
        copy.subscriptions = YouTubeLocalSubscriptionPolicy.validated(copy.subscriptions)
        copy.history = YouTubeLocalHistoryPolicy.validated(copy.history)
        copy.watchLater = YouTubeLocalWatchLaterPolicy.validated(copy.watchLater)
        copy.searchHistory = YouTubeLocalSearchHistory.validated(copy.searchHistory)
        copy.contentFilters = YouTubeLocalContentFilterPolicy.validated(copy.contentFilters)
        return copy
    }

    private func validatedQueue(
        _ queue: YouTubeMusicQueueSnapshot,
        historyLimit: Int
    ) -> YouTubeMusicQueueSnapshot {
        var seen: Set<String> = []
        func validated(_ song: MusicSong) -> MusicSong {
            var copy = song
            while copy.queueEntryID.isEmpty || seen.contains(copy.queueEntryID) {
                copy.regenerateQueueEntryID()
            }
            seen.insert(copy.queueEntryID)
            return copy
        }
        let validatedQueue = YouTubeMusicQueueSnapshot(
            current: queue.current.map(validated),
            upNext: queue.upNext.prefix(Self.maximumPersistedQueueCount).map(validated),
            history: queue.history.prefix(max(0, historyLimit)).map(validated),
            originalQueueIDs: queue.originalQueueIDs
        )
        return YouTubeMusicQueuePolicy.reconcilingOriginalOrder(validatedQueue)
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case settings
        case recents
        case progress
        case favorites
        case musicQueue
        case musicPlaylists
        case savedCollections
        case subscriptions
        case history
        case watchLater
        case searchHistory
        case playbackPreferences
        case contentFilters
    }
}
