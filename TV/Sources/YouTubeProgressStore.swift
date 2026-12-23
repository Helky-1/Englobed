import Foundation
import YouTubeKit

@MainActor
enum YouTubeProgressStore {
    private static var pending: [YouTubeVideoID: YouTubeProgress] = [:]
    private static var flushTask: Task<Void, Never>?

    static func resumeMs(for videoID: YouTubeVideoID) -> Double? {
        guard let progress = YouTubeLocalDataCenter.shared.progress[videoID.rawValue] else {
            return nil
        }
        return YouTubeProgressPolicy.resumeMs(for: progress)
    }

    static func clear(_ videoID: YouTubeVideoID) {
        pending.removeValue(forKey: videoID)
        YouTubeLocalDataCenter.shared.update { snapshot in
            snapshot.progress.removeValue(forKey: videoID.rawValue)
        }
    }

    static func clearAll() {
        flushTask?.cancel()
        flushTask = nil
        pending = [:]
        YouTubeLocalDataCenter.shared.update { snapshot in
            snapshot.progress = [:]
        }
    }

    static func record(
        videoID: YouTubeVideoID,
        position: Double,
        duration: Double,
        immediate: Bool = false
    ) {
        pending[videoID] = YouTubeProgress(
            positionMs: position * 1_000,
            durationMs: duration * 1_000,
            updatedAt: Date.now.timeIntervalSince1970
        )

        if immediate {
            flushTask?.cancel()
            flushTask = nil
            flush()
        } else if flushTask == nil {
            flushTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                flush()
                flushTask = nil
            }
        }
    }

    private static func flush() {
        let entries = pending
        pending = [:]
        guard !entries.isEmpty else { return }
        YouTubeLocalDataCenter.shared.update { snapshot in
            for (videoID, progress) in entries {
                snapshot.record(progress: progress, for: videoID)
            }
        }
    }
}
