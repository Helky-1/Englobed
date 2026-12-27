import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func localSnapshotRoundTripPreservesAllowedData() throws {
    var original = try makeLocalSnapshot().validated()
    original.musicPlaylists = [try #require(YouTubeMusicPlaylistPolicy.making(
        title: "Offline",
        songs: [makeLocalSong(1), makeLocalSong(2)],
        at: 1,
        id: "123e4567-e89b-12d3-a456-426614174000"
    ))]
    original.savedCollections = [makeSavedCollection(1, kind: .album)]
    original.subscriptions = [YouTubeLocalSubscription(
        channelID: makeLocalChannelID(1),
        title: "Channel",
        addedAt: 1
    )]
    original.history = [YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1),
        firstPlayedAt: 1,
        lastPlayedAt: 2,
        progress: makeLocalProgress(1, updatedAt: 2)
    )]
    original.watchLater = [YouTubeLocalWatchLaterEntry(metadata: makeLocalMetadata(2), addedAt: 3)]
    original.searchHistory = ["daft punk"]
    original = try original.validated()
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data)

    #expect(decoded == original)
    #expect(try decoded.validated() == original)
}

@Test func schemaOneRoundTripAndMigrationPreserveLotFourSections() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 1
    let data = try JSONEncoder().encode(original)
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let decoded = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data)

    #expect(Set(object.keys) == Set(["schemaVersion", "settings", "recents", "progress", "favorites", "musicQueue"]))
    #expect(decoded == original)

    let migrated = try decoded.validated()
    #expect(migrated.schemaVersion == 9)
    #expect(migrated.settings == original.settings)
    #expect(migrated.recents == original.recents)
    #expect(migrated.progress == original.progress)
    #expect(migrated.favorites == original.favorites)
    #expect(migrated.musicQueue == original.musicQueue)
    #expect(migrated.subscriptions.isEmpty)
    #expect(migrated.savedCollections.isEmpty)
    #expect(migrated.watchLater.isEmpty)
    #expect(migrated.searchHistory.isEmpty)
    #expect(try migrated.validated() == migrated)
}

@Test func schemaOneMigrationDeduplicatesHistoryWithoutInventingDates() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 1
    original.recents = [makeLocalID(0), makeLocalID(1)]
    original.progress = [
        makeLocalID(0).rawValue: makeLocalProgress(0, updatedAt: 10),
        makeLocalID(3).rawValue: makeLocalProgress(3, updatedAt: 30),
    ]

    let migrated = try original.validated()
    let ids = migrated.history.map(\.videoID)

    #expect(ids.count == Set(ids).count)
    #expect(ids.contains(makeLocalID(0)))
    #expect(ids.contains(makeLocalID(1)))
    #expect(ids.contains(makeLocalID(3)))
    #expect(ids.contains(makeLocalID(5)))
    #expect(migrated.history.first { $0.videoID == makeLocalID(1) }?.lastPlayedAt == 0)
    #expect(migrated.history.first { $0.videoID == makeLocalID(0) }?.lastPlayedAt == 10)
    #expect(migrated.history.first { $0.videoID == makeLocalID(5) }?.metadata.origin == .music)
    #expect(migrated.history.first?.videoID == makeLocalID(3))
}

@Test func localSnapshotContainsOnlyExplicitSectionsAndSettings() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.subscriptions = [YouTubeLocalSubscription(
        channelID: makeLocalChannelID(1),
        title: "Channel",
        thumbnailURL: "https://i.ytimg.com/channel.jpg",
        addedAt: 1
    )]
    snapshot.history = [YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1),
        firstPlayedAt: 1,
        lastPlayedAt: 2,
        progress: makeLocalProgress(1, updatedAt: 2)
    )]
    snapshot.watchLater = [YouTubeLocalWatchLaterEntry(metadata: makeLocalMetadata(2), addedAt: 3)]
    snapshot.searchHistory = ["daft punk"]
    #expect(snapshot.schemaVersion == 9)
    let data = try JSONEncoder().encode(snapshot)
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let settings = try #require(object["settings"] as? [String: Any])

    #expect(Set(object.keys) == Set([
        "schemaVersion", "settings", "recents", "progress", "favorites", "musicQueue",
        "musicPlaylists", "savedCollections", "subscriptions", "history", "watchLater", "searchHistory",
        "playbackPreferences", "contentFilters",
    ]))
    #expect(Set(settings.keys) == Set([
        "youtubeAutoplayNext", "youtubeMaxRecents", "youtubePreferredQualityItag",
        "youtubeLiveCaptions", "youtubeMusicAutoplayNext", "youtubeMusicLyrics",
        "youtubeMusicBackgroundAudio", "youtubeMusicMaxHistory", "youtubeMusicShuffle",
        "youtubeMusicRepeat", "youtubeMusicPlaybackRate", "youtubeMusicPrefetchNext",
    ]))

    let history = try #require(object["history"] as? [[String: Any]])
    let metadata = try #require(history[0]["metadata"] as? [String: Any])
    #expect(Set(history[0].keys) == Set(["metadata", "firstPlayedAt", "lastPlayedAt", "progress"]))
    #expect(Set(metadata.keys) == Set([
        "videoID", "title", "channelName", "channelID", "thumbnailURL", "durationSeconds", "origin",
    ]))

    let json = try #require(String(data: data, encoding: .utf8))
    for forbidden in [
        "httpHeaders", "requiredHttpHeaders", "visitorData", "accessToken", "cookie",
        "streamURL", "signedURL", "hlsURL", "subtitleURL", "manifest", "diagnostic",
        "playSessionId", "sessionGeneration", "PlayRequest", "MediaSource",
    ] {
        #expect(!json.contains(forbidden))
    }
}

@Test func schemaNineValidationPreservesDuplicateVideosAndRepairsQueueEntryIDs() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.musicQueue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "shared"),
        upNext: [
            makeLocalSong(1, title: "Repeated", queueEntryID: "shared"),
            makeLocalSong(2, queueEntryID: ""),
        ],
        history: [makeLocalSong(1, queueEntryID: "shared")]
    )

    let validated = try snapshot.validated()
    let songs = [validated.musicQueue.current].compactMap { $0 }
        + validated.musicQueue.upNext + validated.musicQueue.history

    #expect(songs.map(\.videoID) == [makeLocalID(1), makeLocalID(1), makeLocalID(2), makeLocalID(1)])
    #expect(songs.allSatisfy { !$0.queueEntryID.isEmpty })
    #expect(Set(songs.map(\.queueEntryID)).count == songs.count)
    #expect(try validated.validated() == validated)
}

@Test func localSnapshotValidationPreservesOrderAndAppliesLimits() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.settings.youtubeMaxRecents = 2
    snapshot.settings.youtubeMusicMaxHistory = 2
    snapshot.recents = [makeLocalID(0), makeLocalID(0), makeLocalID(1), makeLocalID(2)]
    snapshot.musicQueue.history = [makeLocalSong(0), makeLocalSong(1), makeLocalSong(2)]
    snapshot.musicQueue.upNext = (0..<1_005).map { makeLocalSong($0) }
    snapshot.progress = Dictionary(uniqueKeysWithValues: (0..<55).map { index in
        (makeLocalID(index).rawValue, makeLocalProgress(index, updatedAt: TimeInterval(index)))
    })

    let validated = try snapshot.validated()

    #expect(validated.recents == [makeLocalID(0), makeLocalID(1)])
    #expect(validated.musicQueue.history.map(\.videoID) == [makeLocalID(0), makeLocalID(1)])
    #expect(validated.musicQueue.upNext.count == YouTubeLocalSnapshot.maximumPersistedQueueCount)
    #expect(validated.progress.count == YouTubeLocalSnapshot.progressLimit)
    #expect(validated.progress[makeLocalID(0).rawValue] == nil)
    #expect(validated.progress[makeLocalID(54).rawValue] != nil)
}

@Test func localSnapshotValidationDropsInvalidResumePositions() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.progress = [
        makeLocalID(0).rawValue: YouTubeProgress(positionMs: 4_999, durationMs: 120_000, updatedAt: 1),
        makeLocalID(1).rawValue: YouTubeProgress(positionMs: 114_000, durationMs: 120_000, updatedAt: 2),
        makeLocalID(2).rawValue: YouTubeProgress(positionMs: .infinity, durationMs: 120_000, updatedAt: 3),
        makeLocalID(3).rawValue: YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: .nan),
        "invalid": makeLocalProgress(4, updatedAt: 5),
    ]

    #expect(try snapshot.validated().progress.isEmpty)
}

@Test func schemaFourMigrationAddsIndependentMusicPlaybackDefaults() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 4
    original.settings.youtubeMusicAutoplayNext = true
    original.settings.youtubeMusicMaxHistory = 75
    let data = try JSONEncoder().encode(original)
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var settings = try #require(object["settings"] as? [String: Any])
    for key in [
        "youtubeMusicShuffle", "youtubeMusicRepeat",
        "youtubeMusicPlaybackRate", "youtubeMusicPreferredQualityItag",
    ] {
        settings.removeValue(forKey: key)
    }
    object["settings"] = settings
    var queue = try #require(object["musicQueue"] as? [String: Any])
    queue.removeValue(forKey: "originalQueueIDs")
    object["musicQueue"] = queue

    let migratedData = try JSONSerialization.data(withJSONObject: object)
    let migrated = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: migratedData).validated()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.settings.youtubeMusicAutoplayNext)
    #expect(migrated.settings.youtubeMusicMaxHistory == 75)
    #expect(migrated.settings.youtubeMusicShuffle == false)
    #expect(migrated.settings.youtubeMusicRepeat == .off)
    #expect(migrated.settings.youtubeMusicPlaybackRate == 1)
    #expect(migrated.settings.youtubeMusicPreferredQualityItag == nil)
    #expect(migrated.musicQueue.originalQueueIDs == nil)
}

@Test func schemaFiveMigrationAddsEmptyLocalPlaylistsAndPreservesMusicSettings() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 5
    original.settings.youtubeMusicShuffle = true
    original.settings.youtubeMusicRepeat = .all
    original.musicPlaylists = [try #require(YouTubeMusicPlaylistPolicy.making(
        title: "Unexpected future value",
        at: 1,
        id: "123e4567-e89b-12d3-a456-426614174000"
    ))]
    let data = try JSONEncoder().encode(original)
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["musicPlaylists"] = [["id": "unexpected"]]

    let migratedData = try JSONSerialization.data(withJSONObject: object)
    let migrated = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: migratedData).validated()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.musicPlaylists.isEmpty)
    #expect(migrated.settings.youtubeMusicShuffle)
    #expect(migrated.settings.youtubeMusicRepeat == .all)
}

@Test func schemaSixMigrationDisablesPrefetchAndPreservesLocalPlaylists() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 6
    original.settings.youtubeMusicPrefetchNext = true
    original.musicPlaylists = [try #require(YouTubeMusicPlaylistPolicy.making(
        title: "Offline",
        songs: [makeLocalSong(1)],
        at: 1,
        id: "123e4567-e89b-12d3-a456-426614174000"
    ))]

    let migrated = try JSONDecoder().decode(
        YouTubeLocalSnapshot.self,
        from: JSONEncoder().encode(original)
    ).validated()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.settings.youtubeMusicPrefetchNext == false)
    #expect(migrated.musicPlaylists == original.musicPlaylists)
}

@Test func localSnapshotRejectsFutureSchemaAndInvalidSettings() {
    var future = makeLocalSnapshot()
    future.schemaVersion += 1
    var invalid = makeLocalSnapshot()
    invalid.settings.youtubeMaxRecents = 0

    #expect(throws: YouTubeLocalDataError.unsupportedSchemaVersion(10)) { try future.validated() }
    #expect(throws: YouTubeLocalDataError.invalidSettings) { try invalid.validated() }
}
