import Foundation

public enum YouTubeLocalDataError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case invalidSettings
    case corruptSnapshot
    case corruptProgressCheckpoint
    case progressCheckpointTooLarge(Int)
    case corruptLegacyRecents
    case corruptLegacyProgress
    case corruptLegacyFavorites
    case snapshotTooLarge(Int)
    case snapshotMissing
    case storageUnavailable
}
