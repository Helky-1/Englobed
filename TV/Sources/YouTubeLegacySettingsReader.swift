import Foundation
import YouTubeMusicKit

enum YouTubeLegacySettingsReader {
    static func read() -> YouTubeLocalSettings {
        let configuration: [String: Any]
        if let data = PrefStorage.data(.englobedPrefsConfiguration),
           let json = try? JSONSerialization.jsonObject(with: data),
           let dictionary = json as? [String: Any] {
            configuration = dictionary
        } else {
            configuration = [:]
        }

        return YouTubeLocalSettings(
            youtubeAutoplayNext: configuration["EnableYouTubeAutoPlay"] as? Bool ?? false,
            youtubeMaxRecents: positiveInteger(.youtubeMaxRecents, fallback: 8),
            youtubePreferredQualityItag: PrefStorage.object(.youtubePreferredQuality) as? Int,
            youtubeLiveCaptions: bool(.youtubeLiveCaptions, fallback: true),
            youtubeMusicAutoplayNext: bool(.youtubeMusicAutoplayNext, fallback: false),
            youtubeMusicLyrics: bool(.youtubeMusicLyrics, fallback: true),
            youtubeMusicBackgroundAudio: bool(.youtubeMusicBackgroundAudio, fallback: true),
            youtubeMusicMaxHistory: positiveInteger(.youtubeMusicMaxHistory, fallback: 50)
        ).clamped()
    }

    private static func bool(_ key: PrefKey, fallback: Bool) -> Bool {
        PrefStorage.object(key) as? Bool ?? fallback
    }

    private static func positiveInteger(_ key: PrefKey, fallback: Int) -> Int {
        let stored = PrefStorage.integer(key)
        return stored > 0 ? stored : fallback
    }
}
