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
        if let latest = storage.latestSnapshotVersion(),
           latest > YouTubeLocalSnapshot.currentSchemaVersion {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(latest)
        }

        let versions = Array((1...YouTubeLocalSnapshot.currentSchemaVersion).reversed())
        for version in versions {
            guard let data = try storage.readSnapshot(version: version) else { continue }
            let decoded = try decodeSnapshot(data)
            let normalized = try decoded.validated()
            guard decoded.schemaVersion == version else {
                throw YouTubeLocalDataError.corruptSnapshot
            }
            if version == YouTubeLocalSnapshot.currentSchemaVersion {
                if !storage.migrationCompleted(version: version) {
                    try storage.markMigrationCompleted(version: version)
                }
                current = normalized
            } else {
                let written = try writeValidated(normalized)
                try storage.markMigrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
                current = written
            }
            return
        }

        if storage.migrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
            || storage.migrationCompleted(version: 1) {
            throw YouTubeLocalDataError.snapshotMissing
        }

        let migrated = try makeSnapshot(from: storage.readLegacy())
        let written = try writeValidated(migrated)
        try storage.markMigrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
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
            schemaVersion: 1,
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
        guard normalized.schemaVersion == YouTubeLocalSnapshot.currentSchemaVersion else {
            throw YouTubeLocalDataError.corruptSnapshot
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(normalized)
        guard data.count <= YouTubeLocalSnapshot.maximumSnapshotBytes else {
            throw YouTubeLocalDataError.snapshotTooLarge(data.count)
        }
        let verified = try decodeSnapshot(data).validated()
        guard verified == normalized else { throw YouTubeLocalDataError.corruptSnapshot }
        let version = YouTubeLocalSnapshot.currentSchemaVersion
        let previous = try storage.readSnapshot(version: version)
        do {
            try storage.writeSnapshot(data, version: version)
            guard let persisted = try storage.readSnapshot(version: version) else {
                throw YouTubeLocalDataError.snapshotMissing
            }
            guard persisted == data else { throw YouTubeLocalDataError.corruptSnapshot }
            let readBack = try decodeSnapshot(persisted).validated()
            guard readBack == normalized else { throw YouTubeLocalDataError.corruptSnapshot }
            return normalized
        } catch {
            if let previous {
                try? storage.writeSnapshot(previous, version: version)
            } else {
                try? storage.removeSnapshot(version: version)
            }
            throw error
        }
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
