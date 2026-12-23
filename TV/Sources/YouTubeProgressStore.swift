import Foundation
import YouTubeKit

enum YouTubeProgressStore {
    private static let storageKey = "youtube.progress.v1"
    private static let limit = 50

    static func resumeMs(for videoID: YouTubeVideoID) -> Double? {
        var entries = read()
        let key = videoID.rawValue
        guard let progress = entries[key] else { return nil }
        guard let resumeMs = YouTubeProgressPolicy.resumeMs(for: progress) else {
            entries.removeValue(forKey: key)
            write(entries)
            return nil
        }
        return resumeMs
    }

    static func clear(_ videoID: YouTubeVideoID) {
        var entries = read()
        if entries.removeValue(forKey: videoID.rawValue) != nil {
            write(entries)
        }
    }

    static func clearAll() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    static func record(videoID: YouTubeVideoID, position: Double, duration: Double) {
        let key = videoID.rawValue
        let positionMs = position * 1_000
        let durationMs = duration * 1_000
        var entries = read()

        guard YouTubeProgressPolicy.shouldStore(positionMs: positionMs, durationMs: durationMs) else {
            if entries.removeValue(forKey: key) != nil {
                write(entries)
            }
            return
        }

        entries[key] = YouTubeProgress(
            positionMs: positionMs,
            durationMs: durationMs,
            updatedAt: Date().timeIntervalSince1970
        )
        write(YouTubeProgressPolicy.evictingOldest(entries, limit: limit))
    }

    private static func read() -> [String: YouTubeProgress] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [:] }
        return (try? JSONDecoder().decode([String: YouTubeProgress].self, from: data)) ?? [:]
    }

    private static func write(_ entries: [String: YouTubeProgress]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
