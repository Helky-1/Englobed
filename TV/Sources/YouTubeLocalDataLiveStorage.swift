import EnglobeDCore
import Foundation
import YouTubeMusicKit

struct YouTubeLocalDataLiveStorage: YouTubeLocalDataStorage, YouTubeLocalProgressCheckpointStorage, YouTubeLocalBackupStorage {
    static let recentsKey = "youtube.recentVideoIDs"
    static let progressKey = "youtube.progress.v1"
    static let favoritesKey = "youtubeMusic.favorites.v1"
    static let backupKey = "youtube.localData.backup.v2"
    static let previousBackupKey = "youtube.localData.backup.v1"

    var isPurgeable: Bool { true }

    private let directory: URL?
    private let legacyDirectory: URL?

    init(directory: URL? = nil, legacyDirectory: URL? = nil) {
        if let directory {
            self.directory = directory
            self.legacyDirectory = legacyDirectory
        } else {
            let location = EnglobeDStorageLocation()
            self.directory = location?.directory
                .appendingPathComponent("YouTubeLocalData", isDirectory: true)
            self.legacyDirectory = location?.legacyDirectory?
                .appendingPathComponent("YouTubeLocalData", isDirectory: true)
        }
    }

    func latestSnapshotVersion() -> Int? {
        [directory, legacyDirectory]
            .compactMap { $0 }
            .flatMap { snapshotVersions(in: $0) }
            .max()
    }

    func readSnapshot(version: Int) throws -> Data? {
        guard (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(version) else {
            throw YouTubeLocalDataError.unsupportedSchemaVersion(version)
        }
        guard let primaryURL = snapshotURL(version: version) else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let legacyURL = legacyDirectory?.appendingPathComponent(primaryURL.lastPathComponent)
        let snapshotURL = EnglobeDStorageLocation.readableFile(
            primary: primaryURL,
            legacy: legacyURL
        )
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

        let temporary = directory.appendingPathComponent("snapshot-v\(version)-\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary, options: .atomic)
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
        guard let primaryURL = checkpointURL else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let checkpointURL = EnglobeDStorageLocation.readableFile(
            primary: primaryURL,
            legacy: legacyCheckpointURL
        )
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

        let temporary = directory.appendingPathComponent("progress-checkpoint-\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary, options: .atomic)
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
        for url in [checkpointURL, legacyCheckpointURL].compactMap({ $0 }) {
            guard manager.fileExists(atPath: url.path) else { continue }
            try manager.removeItem(at: url)
        }
    }

    func readLocalBackup() throws -> Data? {
        let object = UserDefaults.standard.object(forKey: Self.backupKey)
            ?? UserDefaults.standard.object(forKey: Self.previousBackupKey)
        guard let object else { return nil }
        guard let data = object as? Data else {
            throw YouTubeLocalDataError.corruptLocalBackup
        }
        return data
    }

    func writeLocalBackup(_ data: Data) throws {
        UserDefaults.standard.set(data, forKey: Self.backupKey)
    }

    func removeLocalBackup() throws {
        UserDefaults.standard.removeObject(forKey: Self.backupKey)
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

    private var legacyCheckpointURL: URL? {
        legacyDirectory?.appendingPathComponent("progress-checkpoint.json")
    }

    private func snapshotURL(version: Int) -> URL? {
        guard (1...YouTubeLocalSnapshot.currentSchemaVersion).contains(version) else { return nil }
        return directory?.appendingPathComponent("snapshot-v\(version).json")
    }

    private func snapshotVersions(in directory: URL) -> [Int] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return []
        }
        return files.compactMap { url in
            let name = url.lastPathComponent
            guard name.hasPrefix("snapshot-v"), name.hasSuffix(".json") else { return nil }
            let raw = name.dropFirst("snapshot-v".count).dropLast(".json".count)
            return Int(raw)
        }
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
        case 8: return .youtubeLocalDataMigratedV8
        case 9: return .youtubeLocalDataMigratedV9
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
}
