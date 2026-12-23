import Foundation
import YouTubeKit

public struct YouTubeLocalHistoryEntry: Codable, Equatable, Sendable, Identifiable {
    public let metadata: YouTubeLocalVideoMetadata
    public let firstPlayedAt: TimeInterval
    public let lastPlayedAt: TimeInterval
    public let progress: YouTubeProgress?

    public var id: String { metadata.videoID.rawValue }
    public var videoID: YouTubeVideoID { metadata.videoID }

    public init(
        metadata: YouTubeLocalVideoMetadata,
        firstPlayedAt: TimeInterval,
        lastPlayedAt: TimeInterval,
        progress: YouTubeProgress? = nil
    ) {
        self.metadata = metadata
        self.firstPlayedAt = firstPlayedAt
        self.lastPlayedAt = lastPlayedAt
        self.progress = progress
    }

    public func validated() -> YouTubeLocalHistoryEntry? {
        guard firstPlayedAt.isFinite,
              lastPlayedAt.isFinite,
              firstPlayedAt >= 0,
              lastPlayedAt >= firstPlayedAt else {
            return nil
        }
        let validProgress = progress.flatMap { value -> YouTubeProgress? in
            guard value.updatedAt.isFinite,
                  value.updatedAt >= 0,
                  YouTubeProgressPolicy.resumeMs(for: value) != nil else {
                return nil
            }
            return value
        }
        return YouTubeLocalHistoryEntry(
            metadata: metadata.validated(),
            firstPlayedAt: firstPlayedAt,
            lastPlayedAt: lastPlayedAt,
            progress: validProgress
        )
    }
}
