import Foundation
import YouTubeKit

@MainActor
enum YouTubeProgressStore {
    private static var pending: [YouTubeVideoID: YouTubeProgress] = [:]
    private static var flushTask: Task<Void, Never>?

    static func resumeMs(for videoID: YouTubeVideoID) -> Double? {
        if let pending = pending[videoID] {
            return YouTubeProgressPolicy.resumeMs(for: pending)
        }
        guard let progress = YouTubeLocalDataCenter.shared.progress[videoID.rawValue] else {
            return nil
        }
        return YouTubeProgressPolicy.resumeMs(for: progress)
    }

    static func clear(_ videoID: YouTubeVideoID) {
        pending.removeValue(forKey: videoID)
        if pending.isEmpty {
            flushTask?.cancel()
            flushTask = nil
        }
        YouTubeLocalDataCenter.shared.update { snapshot in
            snapshot.clearProgress(for: videoID)
        }
    }

    static func clearAll() {
        flushTask?.cancel()
        flushTask = nil
        pending = [:]
        YouTubeLocalDataCenter.shared.update { snapshot in
            snapshot.clearAllProgress()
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
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { return }
                flush()
                flushTask = nil
            }
        }
    }

    private static func flush() {
        let entries = pending.reduce(into: [String: YouTubeProgress]()) { result, pair in
            result[pair.key.rawValue] = pair.value
        }
        pending = [:]
        guard !entries.isEmpty else { return }
        YouTubeLocalDataCenter.shared.updateProgress(entries)
    }
}
