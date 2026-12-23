import Foundation
import YouTubeKit

public struct YouTubeLocalWatchLaterEntry: Codable, Equatable, Sendable, Identifiable {
    public let metadata: YouTubeLocalVideoMetadata
    public let addedAt: TimeInterval

    public var id: String { metadata.videoID.rawValue }
    public var videoID: YouTubeVideoID { metadata.videoID }

    public init(metadata: YouTubeLocalVideoMetadata, addedAt: TimeInterval) {
        self.metadata = metadata
        self.addedAt = addedAt
    }

    public func validated() -> YouTubeLocalWatchLaterEntry? {
        guard addedAt.isFinite, addedAt >= 0 else { return nil }
        return YouTubeLocalWatchLaterEntry(
            metadata: metadata.validated(),
            addedAt: addedAt
        )
    }
}
