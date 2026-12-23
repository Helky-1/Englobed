import Foundation
import YouTubeKit

public actor YouTubeLocalDataRepository {
    private let storage: any YouTubeLocalDataStorage
    private var current: YouTubeLocalSnapshot?

    public init(storage: any YouTubeLocalDataStorage) {
        self.storage = storage
    }

    public func snapshot() async throws -> YouTubeLocalSnapshot {
        try ensureLoaded()
        guard let current else { throw YouTubeLocalDataError.corruptSnapshot }
        return current
    }

    public func update(
        _ transform: @Sendable (inout YouTubeLocalSnapshot) -> Void
    ) async throws -> YouTubeLocalSnapshot {
        try ensureLoaded()
        guard var updated = current else { throw YouTubeLocalDataError.corruptSnapshot }
        transform(&updated)
        let written = try writeValidated(updated)
        current = written
        return written
    }

    private func ensureLoaded() throws {
        if current != nil { return }

        if let data = try storage.readSnapshot() {
            let decoded = try decodeSnapshot(data)
            let normalized = try decoded.validated()
            if !storage.migrationCompleted() {
                try storage.markMigrationCompleted()
            }
            current = normalized
            return
        }

        if storage.migrationCompleted() {
            throw YouTubeLocalDataError.snapshotMissing
        }

        let migrated = try makeSnapshot(from: storage.readLegacy())
        let written = try writeValidated(migrated)
        try storage.markMigrationCompleted()
        current = written
    }

    private func makeSnapshot(from legacy: YouTubeLegacyLocalData) throws -> YouTubeLocalSnapshot {
        let progress: [String: YouTubeProgress]
        if let data = legacy.progressJSON {
            do {
                progress = try JSONDecoder().decode([String: YouTubeProgress].self, from: data)
            } catch {
                throw YouTubeLocalDataError.corruptLegacyProgress
            }
        } else {
            progress = [:]
        }

        let favorites: MusicFavorites
        if let data = legacy.favoritesJSON {
            do {
                favorites = try JSONDecoder().decode(MusicFavorites.self, from: data)
            } catch {
                throw YouTubeLocalDataError.corruptLegacyFavorites
            }
        } else {
            favorites = MusicFavorites()
        }

        return YouTubeLocalSnapshot(
            settings: legacy.settings.clamped(),
            recents: YouTubeRecents.validatedIDs(
                from: legacy.recentVideoIDs ?? [],
                limit: legacy.settings.clamped().youtubeMaxRecents
            ),
            progress: progress,
            favorites: favorites,
            musicQueue: .empty
        )
    }

    private func writeValidated(_ snapshot: YouTubeLocalSnapshot) throws -> YouTubeLocalSnapshot {
        let normalized = try snapshot.validated()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(normalized)
        guard data.count <= YouTubeLocalSnapshot.maximumSnapshotBytes else {
            throw YouTubeLocalDataError.snapshotTooLarge(data.count)
        }
        let verified = try decodeSnapshot(data).validated()
        guard verified == normalized else { throw YouTubeLocalDataError.corruptSnapshot }
        try storage.writeSnapshot(data)
        return normalized
    }

    private func decodeSnapshot(_ data: Data) throws -> YouTubeLocalSnapshot {
        guard data.count <= YouTubeLocalSnapshot.maximumSnapshotBytes else {
            throw YouTubeLocalDataError.snapshotTooLarge(data.count)
        }
        do {
            return try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data)
        } catch {
            throw YouTubeLocalDataError.corruptSnapshot
        }
    }
}
