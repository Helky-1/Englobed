import Foundation
import YouTubeKit

public struct YouTubeLocalSnapshot: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let progressLimit = 50
    public static let maximumPersistedQueueCount = 1_000
    public static let maximumSnapshotBytes = 2 * 1_024 * 1_024

    public var schemaVersion: Int
    public var settings: YouTubeLocalSettings
    public var recents: [YouTubeVideoID]
    public var progress: [String: YouTubeProgress]
    public var favorites: MusicFavorites
    public var musicQueue: YouTubeMusicQueueSnapshot

    public init(
        schemaVersion: Int = YouTubeLocalSnapshot.currentSchemaVersion,
        settings: YouTubeLocalSettings = YouTubeLocalSettings(),
        recents: [YouTubeVideoID] = [],
        progress: [String: YouTubeProgress] = [:],
        favorites: MusicFavorites = MusicFavorites(),
        musicQueue: YouTubeMusicQueueSnapshot = .empty
    ) {
        self.schemaVersion = schemaVersion
        self.settings = settings
        self.recents = recents
        self.progress = progress
        self.favorites = favorites
        self.musicQueue = musicQueue
    }

    public func validated() throws -> YouTubeLocalSnapshot {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(schemaVersion)
        }
        try settings.validate()

        var copy = self
        copy.recents = YouTubeRecents.validatedIDs(
            from: recents.map(\.rawValue),
            limit: settings.youtubeMaxRecents
        )

        var validProgress: [String: YouTubeProgress] = [:]
        for key in progress.keys.sorted() {
            guard let videoID = YouTubeVideoID(key),
                  validProgress[videoID.rawValue] == nil,
                  let value = progress[key],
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
        copy.favorites = MusicFavorites(songs: favorites.songs)

        let upNext = uniqueSongs(musicQueue.upNext).prefix(Self.maximumPersistedQueueCount)
        let history = uniqueSongs(musicQueue.history).prefix(settings.youtubeMusicMaxHistory)
        copy.musicQueue = YouTubeMusicQueueSnapshot(
            current: musicQueue.current,
            upNext: Array(upNext),
            history: Array(history)
        )
        return copy
    }

    private func uniqueSongs(_ songs: [MusicSong]) -> [MusicSong] {
        var seen: Set<YouTubeVideoID> = []
        return songs.filter { seen.insert($0.videoID).inserted }
    }
}
