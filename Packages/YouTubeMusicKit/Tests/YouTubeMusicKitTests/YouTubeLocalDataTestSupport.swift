import Foundation
import YouTubeKit
@testable import YouTubeMusicKit

func makeLocalID(_ value: Int) -> YouTubeVideoID {
    let suffix = String(value)
    let raw = String(repeating: "0", count: 11 - suffix.count) + suffix
    guard let id = YouTubeVideoID(raw) else {
        preconditionFailure("Invalid test video ID")
    }
    return id
}

func makeLocalChannelID(_ value: Int) -> YouTubeChannelID {
    let suffix = String(value)
    let raw = "UC" + String(repeating: "0", count: 22 - suffix.count) + suffix
    guard let id = YouTubeChannelID(raw) else {
        preconditionFailure("Invalid test channel ID")
    }
    return id
}

func makeLocalSong(_ value: Int, title: String? = nil, queueEntryID: String? = nil) -> MusicSong {
    MusicSong(
        videoID: makeLocalID(value),
        title: title ?? "Song \(value)",
        artists: ["Artist"],
        album: "Album",
        albumBrowseID: "MPREb_album_\(value)",
        artistBrowseIDs: ["MPREb_artist"],
        durationSeconds: 180,
        queueEntryID: queueEntryID ?? "test-entry-\(value)"
    )
}

func makeSavedCollection(
    _ value: Int,
    kind: MusicCollectionKind = .album,
    title: String? = nil
) -> YouTubeMusicSavedCollection {
    YouTubeMusicSavedCollection(
        browseID: "saved-\(value)",
        title: title ?? "Saved \(value)",
        kind: kind,
        params: "params-\(value)",
        subtitle: "Subtitle \(value)",
        thumbnailURL: "https://i.ytimg.com/saved-\(value).jpg",
        addedAt: TimeInterval(value)
    )
}

func makeLocalProgress(_ value: Int, updatedAt: TimeInterval) -> YouTubeProgress {
    YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: updatedAt)
}

func makeLocalMetadata(
    _ value: Int,
    title: String? = nil,
    origin: YouTubeLocalPlaybackOrigin = .youtube,
    isShort: Bool? = nil
) -> YouTubeLocalVideoMetadata {
    let videoID = makeLocalID(value)
    return YouTubeLocalVideoMetadata(
        videoID: videoID,
        title: title ?? "Video \(value)",
        channelName: "Channel",
        channelID: makeLocalChannelID(value),
        thumbnailURL: "https://i.ytimg.com/vi/\(videoID.rawValue)/hqdefault.jpg",
        durationSeconds: 180,
        origin: origin,
        isShort: isShort
    )
}

func makeLocalSnapshot() -> YouTubeLocalSnapshot {
    YouTubeLocalSnapshot(
        settings: YouTubeLocalSettings(
            youtubeMaxRecents: 20,
            youtubePreferredQualityItag: 136,
            youtubeMusicMaxHistory: 20
        ),
        recents: [makeLocalID(0), makeLocalID(1)],
        progress: [makeLocalID(0).rawValue: makeLocalProgress(0, updatedAt: 10)],
        favorites: MusicFavorites(songs: [makeLocalSong(2)]),
        musicQueue: YouTubeMusicQueueSnapshot(
            current: makeLocalSong(3),
            upNext: [makeLocalSong(4)],
            history: [makeLocalSong(5)]
        )
    )
}

func makeLocalBackupSnapshot() -> YouTubeLocalSnapshot {
    var snapshot = makeLocalSnapshot()
    snapshot.subscriptions = [
        YouTubeLocalSubscription(
            channelID: makeLocalChannelID(1),
            title: "Channel 1",
            addedAt: 1
        ),
        YouTubeLocalSubscription(
            channelID: makeLocalChannelID(2),
            title: "Channel 2",
            addedAt: 2
        ),
    ]
    snapshot.musicPlaylists = [
        YouTubeMusicPlaylist(
            id: "123e4567-e89b-12d3-a456-426614174000",
            title: "Backup playlist",
            songs: [
                makeLocalSong(10, title: "First occurrence", queueEntryID: "backup-occurrence-1"),
                makeLocalSong(10, title: "Second occurrence", queueEntryID: "backup-occurrence-2"),
            ],
            createdAt: 3,
            updatedAt: 4
        ),
    ]
    snapshot.favorites = MusicFavorites(songs: [
        makeLocalSong(20, title: "Favorite", queueEntryID: "backup-favorite"),
    ])
    snapshot.watchLater = [
        YouTubeLocalWatchLaterEntry(
            metadata: makeLocalMetadata(30, title: "Later", origin: .music),
            addedAt: 5
        ),
    ]
    snapshot.savedCollections = [
        makeSavedCollection(40, kind: .album),
        makeSavedCollection(41, kind: .playlist),
        makeSavedCollection(42, kind: .artist),
    ]
    return snapshot
}

final class MockLocalDataStorage: @unchecked Sendable, YouTubeLocalDataStorage, YouTubeLocalProgressCheckpointStorage, YouTubeLocalBackupStorage {
    let isPurgeable: Bool
    private let lock = NSLock()
    private var data: [Int: Data]
    private var legacy: Result<YouTubeLegacyLocalData, any Error>
    private var writeError: (any Error)?
    private var markerError: (any Error)?
    private var readError: (any Error)?
    private var readErrorAfterNextWrite: (any Error)?
    private var markers: [Int: Bool]
    private var writes = 0
    private var checkpoint: Data?
    private var checkpointWrites = 0
    private var backup: Data?
    private var backupWriteError: (any Error)?
    private var backupReadError: (any Error)?
    private var backupReadErrorAfterNextWrite: (any Error)?

    init(
        snapshot: Data? = nil,
        legacy: YouTubeLegacyLocalData = YouTubeLegacyLocalData(),
        migrationCompleted: Bool = false,
        version: Int = YouTubeLocalSnapshot.currentSchemaVersion,
        progressCheckpoint: Data? = nil,
        isPurgeable: Bool = false,
        backup: Data? = nil
    ) {
        self.isPurgeable = isPurgeable
        data = snapshot.map { [version: $0] } ?? [:]
        self.legacy = .success(legacy)
        markers = [version: migrationCompleted]
        checkpoint = progressCheckpoint
        self.backup = backup
    }

    func latestSnapshotVersion() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return data.keys.max()
    }

    func readSnapshot(version: Int) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        if let readError {
            self.readError = nil
            throw readError
        }
        return data[version]
    }

    func writeSnapshot(_ data: Data, version: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        writes += 1
        if let writeError { throw writeError }
        self.data[version] = data
        if let readErrorAfterNextWrite {
            readError = readErrorAfterNextWrite
            self.readErrorAfterNextWrite = nil
        }
    }

    func removeSnapshot(version: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        data[version] = nil
    }

    func readProgressCheckpoint() throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return checkpoint
    }

    func writeProgressCheckpoint(_ data: Data) throws {
        lock.lock()
        defer { lock.unlock() }
        checkpointWrites += 1
        if let writeError { throw writeError }
        checkpoint = data
    }

    func removeProgressCheckpoint() throws {
        lock.lock()
        defer { lock.unlock() }
        checkpoint = nil
    }

    func readLocalBackup() throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        if let backupReadError {
            self.backupReadError = nil
            throw backupReadError
        }
        return backup
    }

    func writeLocalBackup(_ data: Data) throws {
        lock.lock()
        defer { lock.unlock() }
        if let backupWriteError { throw backupWriteError }
        backup = data
        if let backupReadErrorAfterNextWrite {
            backupReadError = backupReadErrorAfterNextWrite
            self.backupReadErrorAfterNextWrite = nil
        }
    }

    func removeLocalBackup() throws {
        lock.lock()
        defer { lock.unlock() }
        backup = nil
    }

    func readLegacy() throws -> YouTubeLegacyLocalData {
        lock.lock()
        defer { lock.unlock() }
        switch legacy {
        case .success(let value): return value
        case .failure(let error): throw error
        }
    }

    func migrationCompleted(version: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return markers[version] == true
    }

    func markMigrationCompleted(version: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        if let markerError { throw markerError }
        markers[version] = true
    }

    func setWriteError(_ error: (any Error)?) {
        lock.lock()
        defer { lock.unlock() }
        writeError = error
    }

    func setMarkerError(_ error: (any Error)?) {
        lock.lock()
        defer { lock.unlock() }
        markerError = error
    }

    func setReadErrorAfterNextWrite(_ error: (any Error)?) {
        lock.lock()
        defer { lock.unlock() }
        readErrorAfterNextWrite = error
    }

    func setLegacy(_ value: Result<YouTubeLegacyLocalData, any Error>) {
        lock.lock()
        defer { lock.unlock() }
        legacy = value
    }

    func storedSnapshot(version: Int = YouTubeLocalSnapshot.currentSchemaVersion) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return data[version]
    }

    func migrationCompleted() -> Bool {
        migrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
    }

    func storedProgressCheckpoint() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return checkpoint
    }

    func setProgressCheckpoint(_ data: Data?) {
        lock.lock()
        defer { lock.unlock() }
        checkpoint = data
    }

    func progressCheckpointWriteCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return checkpointWrites
    }

    func setBackupWriteError(_ error: (any Error)?) {
        lock.lock()
        defer { lock.unlock() }
        backupWriteError = error
    }

    func setBackupReadErrorAfterNextWrite(_ error: (any Error)?) {
        lock.lock()
        defer { lock.unlock() }
        backupReadErrorAfterNextWrite = error
    }

    func storedLocalBackup() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return backup
    }

    func setStoredLocalBackup(_ data: Data?) {
        lock.lock()
        defer { lock.unlock() }
        backup = data
    }

    func writeCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return writes
    }
}
