import Foundation

public protocol YouTubeLocalDataStorage: Sendable {
    func readSnapshot() throws -> Data?
    func writeSnapshot(_ data: Data) throws
    func readLegacy() throws -> YouTubeLegacyLocalData
    func migrationCompleted() -> Bool
    func markMigrationCompleted() throws
}
