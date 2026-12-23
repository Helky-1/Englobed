import Foundation
import YouTubeMusicKit

struct YouTubeLocalDataLiveStorage: YouTubeLocalDataStorage {
    static let recentsKey = "youtube.recentVideoIDs"
    static let progressKey = "youtube.progress.v1"
    static let favoritesKey = "youtubeMusic.favorites.v1"

    private let directory: URL?
    private let snapshotURL: URL?

    init(directory: URL? = nil) {
        let resolvedDirectory: URL?
        if let directory {
            resolvedDirectory = directory
        } else {
            resolvedDirectory = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first?
                .appendingPathComponent("EnglobeD", isDirectory: true)
                .appendingPathComponent("YouTubeLocalData", isDirectory: true)
        }
        self.directory = resolvedDirectory
        snapshotURL = resolvedDirectory?.appendingPathComponent("snapshot-v1.json")
    }

    func readSnapshot() throws -> Data? {
        guard let snapshotURL else { throw YouTubeLocalDataError.storageUnavailable }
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

    func writeSnapshot(_ data: Data) throws {
        guard let directory, let snapshotURL else {
            throw YouTubeLocalDataError.storageUnavailable
        }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try excludeFromBackup(directory)

        let temporary = directory.appendingPathComponent("snapshot-\(UUID().uuidString).tmp")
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

    func readLegacy() throws -> YouTubeLegacyLocalData {
        YouTubeLegacyLocalData(
            recentVideoIDs: try legacyStrings(forKey: Self.recentsKey),
            progressJSON: try legacyData(forKey: Self.progressKey),
            favoritesJSON: try legacyData(forKey: Self.favoritesKey),
            settings: YouTubeLegacySettingsReader.read()
        )
    }

    func migrationCompleted() -> Bool {
        UserDefaults.standard.bool(forKey: PrefKey.youtubeLocalDataMigrated.rawValue)
    }

    func markMigrationCompleted() throws {
        UserDefaults.standard.set(true, forKey: PrefKey.youtubeLocalDataMigrated.rawValue)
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
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
}
