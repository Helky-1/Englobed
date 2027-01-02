import Foundation
import YouTubeKit

public actor YouTubeLocalDataRepository {
    private let storage: any YouTubeLocalDataStorage
    private var baseCurrent: YouTubeLocalSnapshot?
    private var current: YouTubeLocalSnapshot?

    private var checkpointStorage: (any YouTubeLocalProgressCheckpointStorage)? {
        storage as? any YouTubeLocalProgressCheckpointStorage
    }

    private var backupStorage: (any YouTubeLocalBackupStorage)? {
        storage as? any YouTubeLocalBackupStorage
    }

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
        try checkpointStorage?.removeProgressCheckpoint()
        baseCurrent = written
        current = written
        return written
    }

    public func updateMusicQueueForStartup(
        initial: YouTubeMusicQueueSnapshot,
        initialRevision: YouTubeMusicQueueRevision,
        requested: YouTubeMusicQueueSnapshot,
        latestRevision: YouTubeMusicQueueRevision,
        historyLimit: Int
    ) async throws -> YouTubeMusicQueueStartupRepositoryResult {
        try ensureLoaded()
        guard var updated = current else { throw YouTubeLocalDataError.corruptSnapshot }
        let decision = YouTubeMusicQueueStartupPolicy.decide(
            initial: initial,
            requested: requested,
            latest: updated.musicQueue,
            historyLimit: historyLimit,
            initialRevision: initialRevision,
            latestRevision: latestRevision
        )
        switch decision {
        case let .reject(reason):
            return .rejected(reason)
        case let .commit(queue):
            updated.save(musicQueue: queue)
            let written = try writeValidated(updated)
            try checkpointStorage?.removeProgressCheckpoint()
            baseCurrent = written
            current = written
            return .saved(written)
        }
    }

    public func replace(with snapshot: YouTubeLocalSnapshot) async throws -> YouTubeLocalSnapshot {
        try ensureLoaded()
        let normalized = try snapshot.validated()
        guard normalized == snapshot,
              normalized.schemaVersion == YouTubeLocalSnapshot.currentSchemaVersion else {
            throw YouTubeLocalDataError.corruptTransfer
        }
        let written = try writeValidated(normalized)
        try checkpointStorage?.removeProgressCheckpoint()
        baseCurrent = written
        current = written
        return written
    }

    public func updateProgressCheckpoint(
        _ entries: [String: YouTubeProgress]
    ) async throws -> YouTubeLocalSnapshot {
        try ensureLoaded()
        guard let baseCurrent else { throw YouTubeLocalDataError.corruptSnapshot }
        if entries.values.contains(where: { !isValid($0) }) {
            return try await updateProgressSnapshot(entries)
        }
        guard let checkpointStorage else {
            return try await updateProgressSnapshot(entries)
        }

        var checkpoint = try readProgressCheckpoint() ?? YouTubeLocalProgressCheckpoint()
        for (key, value) in entries {
            guard let videoID = YouTubeVideoID(key) else { continue }
            if let existing = checkpoint.progress[videoID.rawValue],
               existing.updatedAt > value.updatedAt {
                continue
            }
            checkpoint.progress[videoID.rawValue] = value
        }
        let normalized = checkpoint.validated()
        if normalized.progress.isEmpty {
            try checkpointStorage.removeProgressCheckpoint()
        } else {
            try writeProgressCheckpoint(normalized)
        }
        let updated = normalized.applying(to: baseCurrent)
        current = updated
        return updated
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
            let loaded: YouTubeLocalSnapshot
            if version == YouTubeLocalSnapshot.currentSchemaVersion {
                if !storage.migrationCompleted(version: version) {
                    try storage.markMigrationCompleted(version: version)
                }
                loaded = normalized
                try writeLocalBackup(loaded)
            } else {
                loaded = try writeValidated(normalized)
                try storage.markMigrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
            }
            baseCurrent = loaded
            current = try applyingProgressCheckpoint(to: loaded)
            return
        }

        if !storage.isPurgeable,
           (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(where: {
               storage.migrationCompleted(version: $0)
           }) {
            throw YouTubeLocalDataError.snapshotMissing
        }

        if let backup = try readLocalBackup() {
            let legacy = try makeSnapshot(from: storage.readLegacy())
            let currentLegacy = try legacy.validated()
            let restored = try backup.applying(to: currentLegacy)
            let written = try writeValidated(restored)
            try storage.markMigrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
            baseCurrent = written
            current = try applyingProgressCheckpoint(to: written)
            return
        }

        let migrated = try makeSnapshot(from: storage.readLegacy())
        let written = try writeValidated(migrated)
        try storage.markMigrationCompleted(version: YouTubeLocalSnapshot.currentSchemaVersion)
        baseCurrent = written
        current = try applyingProgressCheckpoint(to: written)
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

    private func updateProgressSnapshot(
        _ entries: [String: YouTubeProgress]
    ) async throws -> YouTubeLocalSnapshot {
        try await update { snapshot in
            for (key, value) in entries {
                guard let videoID = YouTubeVideoID(key) else { continue }
                snapshot.record(progress: value, for: videoID)
            }
        }
    }

    private func applyingProgressCheckpoint(
        to snapshot: YouTubeLocalSnapshot
    ) throws -> YouTubeLocalSnapshot {
        guard let checkpoint = try readProgressCheckpoint() else { return snapshot }
        return checkpoint.applying(to: snapshot)
    }

    private func readProgressCheckpoint() throws -> YouTubeLocalProgressCheckpoint? {
        guard let checkpointStorage,
              let data = try checkpointStorage.readProgressCheckpoint() else {
            return nil
        }
        return try decodeProgressCheckpoint(data).validated()
    }

    private func writeProgressCheckpoint(_ checkpoint: YouTubeLocalProgressCheckpoint) throws {
        guard let checkpointStorage else { return }
        let normalized = checkpoint.validated()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(normalized)
        guard data.count <= YouTubeLocalProgressCheckpoint.maximumBytes else {
            throw YouTubeLocalDataError.progressCheckpointTooLarge(data.count)
        }
        let verified = try decodeProgressCheckpoint(data).validated()
        guard verified == normalized else { throw YouTubeLocalDataError.corruptProgressCheckpoint }
        let previous = try checkpointStorage.readProgressCheckpoint()
        do {
            try checkpointStorage.writeProgressCheckpoint(data)
            guard let persisted = try checkpointStorage.readProgressCheckpoint() else {
                throw YouTubeLocalDataError.corruptProgressCheckpoint
            }
            guard persisted == data else { throw YouTubeLocalDataError.corruptProgressCheckpoint }
            let readBack = try decodeProgressCheckpoint(persisted).validated()
            guard readBack == normalized else { throw YouTubeLocalDataError.corruptProgressCheckpoint }
        } catch {
            if let previous {
                try? checkpointStorage.writeProgressCheckpoint(previous)
            } else {
                try? checkpointStorage.removeProgressCheckpoint()
            }
            throw error
        }
    }

    private func decodeProgressCheckpoint(_ data: Data) throws -> YouTubeLocalProgressCheckpoint {
        guard data.count <= YouTubeLocalProgressCheckpoint.maximumBytes else {
            throw YouTubeLocalDataError.progressCheckpointTooLarge(data.count)
        }
        do {
            return try JSONDecoder().decode(YouTubeLocalProgressCheckpoint.self, from: data)
        } catch {
            throw YouTubeLocalDataError.corruptProgressCheckpoint
        }
    }

    private func isValid(_ value: YouTubeProgress) -> Bool {
        value.updatedAt.isFinite && value.updatedAt >= 0 &&
            YouTubeProgressPolicy.resumeMs(for: value) != nil
    }

    private func readLocalBackup() throws -> YouTubeLocalBackup? {
        guard let backupStorage,
              let data = try backupStorage.readLocalBackup() else {
            return nil
        }
        return try YouTubeLocalBackupCompactor.decode(data)
    }

    private func writeLocalBackup(_ snapshot: YouTubeLocalSnapshot) throws {
        guard let backupStorage else { return }
        let encoded = try YouTubeLocalBackupCompactor.encoded(
            YouTubeLocalBackup(snapshot: snapshot)
        )
        let previous = try backupStorage.readLocalBackup()
        do {
            try backupStorage.writeLocalBackup(encoded.data)
            guard let persisted = try backupStorage.readLocalBackup() else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
            guard persisted == encoded.data else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
            let readBack = try YouTubeLocalBackupCompactor.decode(persisted)
            guard readBack == encoded.backup else {
                throw YouTubeLocalDataError.corruptLocalBackup
            }
        } catch {
            if let previous {
                try? backupStorage.writeLocalBackup(previous)
            } else {
                try? backupStorage.removeLocalBackup()
            }
            throw error
        }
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
            try writeLocalBackup(normalized)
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
