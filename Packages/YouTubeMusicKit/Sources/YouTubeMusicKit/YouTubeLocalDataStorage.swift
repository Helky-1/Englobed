import Foundation

public protocol YouTubeLocalDataStorage: Sendable {
    var isPurgeable: Bool { get }
    func latestSnapshotVersion() -> Int?
    func readSnapshot(version: Int) throws -> Data?
    func writeSnapshot(_ data: Data, version: Int) throws
    func removeSnapshot(version: Int) throws
    func readLegacy() throws -> YouTubeLegacyLocalData
    func migrationCompleted(version: Int) -> Bool
    func markMigrationCompleted(version: Int) throws
}

public extension YouTubeLocalDataStorage {
    var isPurgeable: Bool { false }
}

public protocol YouTubeLocalBackupStorage: Sendable {
    func readLocalBackup() throws -> Data?
    func writeLocalBackup(_ data: Data) throws
    func removeLocalBackup() throws
}
