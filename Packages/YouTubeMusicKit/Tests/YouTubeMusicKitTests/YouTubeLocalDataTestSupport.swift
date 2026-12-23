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

func makeLocalSong(_ value: Int, title: String? = nil) -> MusicSong {
    MusicSong(
        videoID: makeLocalID(value),
        title: title ?? "Song \(value)",
        artists: ["Artist"],
        album: "Album",
        albumBrowseID: "MPREb_album_\(value)",
        artistBrowseIDs: ["MPREb_artist"],
        durationSeconds: 180
    )
}

func makeLocalProgress(_ value: Int, updatedAt: TimeInterval) -> YouTubeProgress {
    YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: updatedAt)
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

final class MockLocalDataStorage: @unchecked Sendable, YouTubeLocalDataStorage {
    private let lock = NSLock()
    private var data: Data?
    private var legacy: Result<YouTubeLegacyLocalData, any Error>
    private var writeError: any Error?
    private var markerError: any Error?
    private var marker: Bool
    private var writes = 0

    init(
        snapshot: Data? = nil,
        legacy: YouTubeLegacyLocalData = YouTubeLegacyLocalData(),
        migrationCompleted: Bool = false
    ) {
        data = snapshot
        self.legacy = .success(legacy)
        marker = migrationCompleted
    }

    func readSnapshot() throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return data
    }

    func writeSnapshot(_ data: Data) throws {
        lock.lock()
        defer { lock.unlock() }
        writes += 1
        if let writeError { throw writeError }
        self.data = data
    }

    func readLegacy() throws -> YouTubeLegacyLocalData {
        lock.lock()
        defer { lock.unlock() }
        switch legacy {
        case .success(let value): return value
        case .failure(let error): throw error
        }
    }

    func migrationCompleted() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return marker
    }

    func markMigrationCompleted() throws {
        lock.lock()
        defer { lock.unlock() }
        if let markerError { throw markerError }
        marker = true
    }

    func setWriteError(_ error: any Error?) {
        lock.lock()
        defer { lock.unlock() }
        writeError = error
    }

    func setMarkerError(_ error: any Error?) {
        lock.lock()
        defer { lock.unlock() }
        markerError = error
    }

    func setLegacy(_ value: Result<YouTubeLegacyLocalData, any Error>) {
        lock.lock()
        defer { lock.unlock() }
        legacy = value
    }

    func storedSnapshot() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return data
    }

    func writeCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return writes
    }
}

struct MockLocalDataFailure: Error, Equatable, Sendable {
    let message: String
}
