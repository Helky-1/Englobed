import Foundation

public struct YouTubeLocalSettings: Codable, Equatable, Sendable {
    public static let maximumRecents = 1_000
    public static let maximumHistory = 1_000
    public static let supportedQualityItags = [137, 136, 135, 134, 133, 160]

    public var youtubeAutoplayNext: Bool
    public var youtubeMaxRecents: Int
    public var youtubePreferredQualityItag: Int?
    public var youtubeLiveCaptions: Bool
    public var youtubeMusicAutoplayNext: Bool
    public var youtubeMusicLyrics: Bool
    public var youtubeMusicBackgroundAudio: Bool
    public var youtubeMusicMaxHistory: Int

    public init(
        youtubeAutoplayNext: Bool = false,
        youtubeMaxRecents: Int = 8,
        youtubePreferredQualityItag: Int? = nil,
        youtubeLiveCaptions: Bool = true,
        youtubeMusicAutoplayNext: Bool = false,
        youtubeMusicLyrics: Bool = true,
        youtubeMusicBackgroundAudio: Bool = true,
        youtubeMusicMaxHistory: Int = 50
    ) {
        self.youtubeAutoplayNext = youtubeAutoplayNext
        self.youtubeMaxRecents = youtubeMaxRecents
        self.youtubePreferredQualityItag = youtubePreferredQualityItag
        self.youtubeLiveCaptions = youtubeLiveCaptions
        self.youtubeMusicAutoplayNext = youtubeMusicAutoplayNext
        self.youtubeMusicLyrics = youtubeMusicLyrics
        self.youtubeMusicBackgroundAudio = youtubeMusicBackgroundAudio
        self.youtubeMusicMaxHistory = youtubeMusicMaxHistory
    }

    public func clamped() -> YouTubeLocalSettings {
        var copy = self
        copy.youtubeMaxRecents = min(max(youtubeMaxRecents, 1), Self.maximumRecents)
        copy.youtubeMusicMaxHistory = min(max(youtubeMusicMaxHistory, 1), Self.maximumHistory)
        if let itag = youtubePreferredQualityItag, !Self.supportedQualityItags.contains(itag) {
            copy.youtubePreferredQualityItag = nil
        }
        return copy
    }

    public func validate() throws {
        guard (1...Self.maximumRecents).contains(youtubeMaxRecents),
              (1...Self.maximumHistory).contains(youtubeMusicMaxHistory),
              youtubePreferredQualityItag.map(Self.supportedQualityItags.contains) != false else {
            throw YouTubeLocalDataError.invalidSettings
        }
    }
}
