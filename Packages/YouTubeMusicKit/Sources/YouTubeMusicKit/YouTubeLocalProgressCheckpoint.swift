import Foundation
import YouTubeKit

public struct YouTubeLocalProgressCheckpoint: Codable, Equatable, Sendable {
    public static let maximumBytes = 64 * 1_024

    public var progress: [String: YouTubeProgress]

    public init(progress: [String: YouTubeProgress] = [:]) {
        self.progress = progress
    }

    public func validated() -> YouTubeLocalProgressCheckpoint {
        var valid: [String: YouTubeProgress] = [:]
        for key in progress.keys.sorted() {
            guard let videoID = YouTubeVideoID(key),
                  valid[videoID.rawValue] == nil,
                  let value = progress[key],
                  value.updatedAt.isFinite,
                  value.updatedAt >= 0,
                  YouTubeProgressPolicy.resumeMs(for: value) != nil else {
                continue
            }
            valid[videoID.rawValue] = value
        }
        return YouTubeLocalProgressCheckpoint(
            progress: YouTubeProgressPolicy.evictingOldest(
                valid,
                limit: YouTubeLocalSnapshot.progressLimit
            )
        )
    }

    public func applying(to snapshot: YouTubeLocalSnapshot) -> YouTubeLocalSnapshot {
        let checkpoint = validated()
        var merged = snapshot
        for key in checkpoint.progress.keys.sorted() {
            guard let videoID = YouTubeVideoID(key),
                  let value = checkpoint.progress[key] else {
                continue
            }
            let existing = [
                merged.progress[key],
                merged.history.first { $0.videoID == videoID }?.progress,
            ].compactMap { $0 }
            if let newest = existing.max(by: { $0.updatedAt < $1.updatedAt }),
               newest.updatedAt > value.updatedAt {
                continue
            }
            merged.record(progress: value, for: videoID)
        }
        return merged
    }
}

public protocol YouTubeLocalProgressCheckpointStorage: Sendable {
    func readProgressCheckpoint() throws -> Data?
    func writeProgressCheckpoint(_ data: Data) throws
    func removeProgressCheckpoint() throws
}
