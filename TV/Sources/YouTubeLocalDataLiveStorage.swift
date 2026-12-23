import Foundation
import YouTubeMusicKit

struct YouTubeLocalDataLiveStorage: YouTubeLocalDataStorage, YouTubeLocalProgressCheckpointStorage {
    static let recentsKey = "youtube.recentVideoIDs"
    static let progressKey = "youtube.progress.v1"
    static let favoritesKey = "youtubeMusic.favorites.v1"

    private let directory: URL?

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            self.directory = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first?
                .appendingPathComponent("EnglobeD", isDirectory: true)
                .appendingPathComponent("YouTubeLocalData", isDirectory: true)
        }
    }

    func latestSnapshotVersion() -> Int? {
        guard let directory,
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
              ) else {
            return nil
        }
        return files.compactMap { url in
            let name = url.lastPathComponent
            guard name.hasPrefix("snapshot-v"), name.hasSuffix(".json") else { return nil }
            let raw = name.dropFirst("snapshot-v".count).dropLast(".json".count)
            return Int(raw)
        }.max()
    }

    func readSnapshot(version: Int) throws -> Data? {
        guard (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(version) else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(version)
        }
        guard let snapshotURL = snapshotURL(version: version) else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        guard manager.fileExists(atPath: snapshotURL.path) else { return nil }
        let attributes = try manager.attributesOfItem(atPath: snapshotURL.path)
        if let size = attributes[.size] as? NSNumber {
            let count = size.intValue
            guard count <= YouTubeLocalSnapshot.maximumSnapshotBytes else {
                throw YouTubeLocalDataError.snapshotTooLarge(count)
            }
        }
        return try Data(contentsOf: snapshotURL, options: .mappedIfSafe)
    }

    func writeSnapshot(_ data: Data, version: Int) throws {
        guard (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(version) else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(version)
        }
        guard let directory, let snapshotURL = snapshotURL(version: version) else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try excludeFromBackup(directory)

        let temporary = directory.appendingPathComponent("snapshot-v\(version)-\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary, options: .atomic)
            try excludeFromBackup(temporary)
            if manager.fileExists(atPath: snapshotURL.path) {
                _ = try manager.replaceItemAt(
                    snapshotURL,
                    withItemAt: temporary,
                    backupItemName: nil,
                    options: .usingNewMetadataOnly
                )
            } else {
                try manager.moveItem(at: temporary, to: snapshotURL)
            }
        } catch {
            try? manager.removeItem(at: temporary)
            throw error
        }
    }

    func removeSnapshot(version: Int) throws {
        guard (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(version) else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(version)
        }
        guard let snapshotURL = snapshotURL(version: version) else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        guard manager.fileExists(atPath: snapshotURL.path) else { return }
        try manager.removeItem(at: snapshotURL)
    }

    func readProgressCheckpoint() throws -> Data? {
        guard let checkpointURL else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        guard manager.fileExists(atPath: checkpointURL.path) else { return nil }
        let attributes = try manager.attributesOfItem(atPath: checkpointURL.path)
        if let size = attributes[.size] as? NSNumber {
            let count = size.intValue
            guard count <= YouTubeLocalProgressCheckpoint.maximumBytes else {
                throw YouTubeLocalDataError.progressCheckpointTooLarge(count)
            }
        }
        return try Data(contentsOf: checkpointURL, options: .mappedIfSafe)
    }

    func writeProgressCheckpoint(_ data: Data) throws {
        guard data.count <= YouTubeLocalProgressCheckpoint.maximumBytes else {
            throw YouTubeLocalDataError.progressCheckpointTooLarge(data.count)
        }
        guard let directory, let checkpointURL else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try excludeFromBackup(directory)

        let temporary = directory.appendingPathComponent("progress-checkpoint-\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary, options: .atomic)
            try excludeFromBackup(temporary)
            if manager.fileExists(atPath: checkpointURL.path) {
                _ = try manager.replaceItemAt(
                    checkpointURL,
                    withItemAt: temporary,
                    backupItemName: nil,
                    options: .usingNewMetadataOnly
                )
            } else {
                try manager.moveItem(at: temporary, to: checkpointURL)
            }
        } catch {
            try? manager.removeItem(at: temporary)
            throw error
        }
    }

    func removeProgressCheckpoint() throws {
        guard let checkpointURL else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        guard manager.fileExists(atPath: checkpointURL.path) else { return }
        try manager.removeItem(at: checkpointURL)
    }

    func readLegacy() throws -> YouTubeLegacyLocalData {
        YouTubeLegacyLocalData(
            recentVideoIDs: try legacyStrings(forKey: Self.recentsKey),
            progressJSON: try legacyData(forKey: Self.progressKey),
            favoritesJSON: try legacyData(forKey: Self.favoritesKey),
            settings: YouTubeLegacySettingsReader.read()
        )
    }

    func migrationCompleted(version: Int) -> Bool {
        guard let key = markerKey(version: version) else { return false }
        return UserDefaults.standard.bool(forKey: key.rawValue)
    }

    func markMigrationCompleted(version: Int) throws {
        guard let key = markerKey(version: version) else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(version)
        }
        UserDefaults.standard.set(true, forKey: key.rawValue)
    }

    private var checkpointURL: URL? {
        directory?.appendingPathComponent("progress-checkpoint.json")
    }

    private func snapshotURL(version: Int) -> URL? {
        guard (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(version) else { return nil }
        return directory?.appendingPathComponent("snapshot-v\(version).json")
    }

    private func markerKey(version: Int) -> PrefKey? {
        switch version {
        case 1: return .youtubeLocalDataMigrated
        case 2: return .youtubeLocalDataMigratedV2
        case 3: return .youtubeLocalDataMigratedV3
        case 4: return .youtubeLocalDataMigratedV4
        case 5: return .youtubeLocalDataMigratedV5
        case 6: return .youtubeLocalDataMigratedV6
        case 7: return .youtubeLocalDataMigratedV7
        default: return nil
        }
    }

    private func legacyStrings(forKey key: String) throws -> [String]? {
        guard let object = UserDefaults.standard.object(forKey: key) else { return nil }
        guard let values = object as? [String] else {
            throw YouTubeLocalDataError.corruptLegacyRecents
        }
        return values
    }

    private func legacyData(forKey key: String) throws -> Data? {
        guard let object = UserDefaults.standard.object(forKey: key) else { return nil }
        guard let data = object as? Data else {
            if key == Self.progressKey { throw YouTubeLocalDataError.corruptLegacyProgress }
            throw YouTubeLocalDataError.corruptLegacyFavorites
        }
        return data
    }

    private func excludeFromBackup(_ url: URL) throws {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
}
