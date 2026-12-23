import Foundation
import YouTubeKit

public enum YouTubeLocalHistoryPolicy: Sendable {
    public static let limit = 500

    public static func validated(_ entries: [YouTubeLocalHistoryEntry]) -> [YouTubeLocalHistoryEntry] {
        merging([], into: entries)
    }

    public static func merging(
        _ incoming: [YouTubeLocalHistoryEntry],
        into entries: [YouTubeLocalHistoryEntry]
    ) -> [YouTubeLocalHistoryEntry] {
        var merged: [YouTubeLocalHistoryEntry] = []
        var indices: [YouTubeVideoID: Int] = [:]
        for entry in entries + incoming {
            guard let candidate = entry.validated() else { continue }
            if let index = indices[candidate.videoID] {
                if candidate.lastPlayedAt > merged[index].lastPlayedAt {
                    merged[index] = candidate
                }
            } else {
                indices[candidate.videoID] = merged.count
                merged.append(candidate)
            }
        }
        return Array(merged.sorted { lhs, rhs in
            if lhs.lastPlayedAt == rhs.lastPlayedAt {
                return lhs.videoID.rawValue < rhs.videoID.rawValue
            }
            return lhs.lastPlayedAt > rhs.lastPlayedAt
        }.prefix(limit))
    }

    public static func recording(
        metadata: YouTubeLocalVideoMetadata,
        at date: TimeInterval,
        in entries: [YouTubeLocalHistoryEntry]
    ) -> [YouTubeLocalHistoryEntry] {
        guard date.isFinite, date >= 0 else { return validated(entries) }
        var current = validated(entries)
        let candidate = YouTubeLocalHistoryEntry(
            metadata: metadata.validated(),
            firstPlayedAt: date,
            lastPlayedAt: date
        )
        if let index = current.firstIndex(where: { $0.videoID == candidate.videoID }) {
            let existing = current[index]
            guard date > existing.lastPlayedAt else { return current }
            let firstPlayedAt = existing.firstPlayedAt == 0
                ? date
                : min(existing.firstPlayedAt, date)
            current[index] = YouTubeLocalHistoryEntry(
                metadata: candidate.metadata,
                firstPlayedAt: firstPlayedAt,
                lastPlayedAt: date,
                progress: existing.progress
            )
        } else {
            current.append(candidate)
        }
        return validated(current)
    }

    public static func updatingProgress(
        _ progress: YouTubeProgress?,
        for videoID: YouTubeVideoID,
        in entries: [YouTubeLocalHistoryEntry]
    ) -> [YouTubeLocalHistoryEntry] {
        var current = validated(entries)
        guard let index = current.firstIndex(where: { $0.videoID == videoID }) else {
            return current
        }
        let existing = current[index]
        let validProgress = progress.flatMap { value -> YouTubeProgress? in
            guard value.updatedAt.isFinite,
                  value.updatedAt >= 0,
                  YouTubeProgressPolicy.resumeMs(for: value) != nil else {
                return nil
            }
            return value
        }
        current[index] = YouTubeLocalHistoryEntry(
            metadata: existing.metadata,
            firstPlayedAt: existing.firstPlayedAt,
            lastPlayedAt: existing.lastPlayedAt,
            progress: validProgress
        )
        return current
    }
}
