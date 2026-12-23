import Foundation

public struct YouTubeLocalSettings: Codable, Equatable, Sendable {
    public static let maximumRecents = 1_000
    public static let maximumHistory = 1_000
    public static let supportedQualityItags = [137, 136, 135, 134, 133, 160]
    public static let supportedMusicPlaybackRates = YouTubeLocalPlaybackPreferences.supportedPlaybackRates

    public var youtubeAutoplayNext: Bool
    public var youtubeMaxRecents: Int
    public var youtubePreferredQualityItag: Int?
    public var youtubeLiveCaptions: Bool
    public var youtubeMusicAutoplayNext: Bool
    public var youtubeMusicLyrics: Bool
    public var youtubeMusicBackgroundAudio: Bool
    public var youtubeMusicMaxHistory: Int
    public var youtubeMusicShuffle: Bool
    public var youtubeMusicRepeat: YouTubeMusicRepeatMode
    public var youtubeMusicPlaybackRate: Double
    public var youtubeMusicPreferredQualityItag: Int?
    public var youtubeMusicPrefetchNext: Bool

    public init(
        youtubeAutoplayNext: Bool = false,
        youtubeMaxRecents: Int = 8,
        youtubePreferredQualityItag: Int? = nil,
        youtubeLiveCaptions: Bool = true,
        youtubeMusicAutoplayNext: Bool = false,
        youtubeMusicLyrics: Bool = true,
        youtubeMusicBackgroundAudio: Bool = true,
        youtubeMusicMaxHistory: Int = 50,
        youtubeMusicShuffle: Bool = false,
        youtubeMusicRepeat: YouTubeMusicRepeatMode = .off,
        youtubeMusicPlaybackRate: Double = 1,
        youtubeMusicPreferredQualityItag: Int? = nil,
        youtubeMusicPrefetchNext: Bool = false
    ) {
        self.youtubeAutoplayNext = youtubeAutoplayNext
        self.youtubeMaxRecents = youtubeMaxRecents
        self.youtubePreferredQualityItag = youtubePreferredQualityItag
        self.youtubeLiveCaptions = youtubeLiveCaptions
        self.youtubeMusicAutoplayNext = youtubeMusicAutoplayNext
        self.youtubeMusicLyrics = youtubeMusicLyrics
        self.youtubeMusicBackgroundAudio = youtubeMusicBackgroundAudio
        self.youtubeMusicMaxHistory = youtubeMusicMaxHistory
        self.youtubeMusicShuffle = youtubeMusicShuffle
        self.youtubeMusicRepeat = youtubeMusicRepeat
        self.youtubeMusicPlaybackRate = youtubeMusicPlaybackRate
        self.youtubeMusicPreferredQualityItag = youtubeMusicPreferredQualityItag
        self.youtubeMusicPrefetchNext = youtubeMusicPrefetchNext
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        youtubeAutoplayNext = try container.decodeIfPresent(Bool.self, forKey: .youtubeAutoplayNext) ?? false
        youtubeMaxRecents = try container.decodeIfPresent(Int.self, forKey: .youtubeMaxRecents) ?? 8
        youtubePreferredQualityItag = try container.decodeIfPresent(Int.self, forKey: .youtubePreferredQualityItag)
        youtubeLiveCaptions = try container.decodeIfPresent(Bool.self, forKey: .youtubeLiveCaptions) ?? true
        youtubeMusicAutoplayNext = try container.decodeIfPresent(Bool.self, forKey: .youtubeMusicAutoplayNext) ?? false
        youtubeMusicLyrics = try container.decodeIfPresent(Bool.self, forKey: .youtubeMusicLyrics) ?? true
        youtubeMusicBackgroundAudio = try container.decodeIfPresent(Bool.self, forKey: .youtubeMusicBackgroundAudio) ?? true
        youtubeMusicMaxHistory = try container.decodeIfPresent(Int.self, forKey: .youtubeMusicMaxHistory) ?? 50
        youtubeMusicShuffle = try container.decodeIfPresent(Bool.self, forKey: .youtubeMusicShuffle) ?? false
        youtubeMusicRepeat = try container.decodeIfPresent(YouTubeMusicRepeatMode.self, forKey: .youtubeMusicRepeat) ?? .off
        youtubeMusicPlaybackRate = try container.decodeIfPresent(Double.self, forKey: .youtubeMusicPlaybackRate) ?? 1
        youtubeMusicPreferredQualityItag = try container.decodeIfPresent(Int.self, forKey: .youtubeMusicPreferredQualityItag)
        youtubeMusicPrefetchNext = try container.decodeIfPresent(Bool.self, forKey: .youtubeMusicPrefetchNext) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(youtubeAutoplayNext, forKey: .youtubeAutoplayNext)
        try container.encode(youtubeMaxRecents, forKey: .youtubeMaxRecents)
        try container.encodeIfPresent(youtubePreferredQualityItag, forKey: .youtubePreferredQualityItag)
        try container.encode(youtubeLiveCaptions, forKey: .youtubeLiveCaptions)
        try container.encode(youtubeMusicAutoplayNext, forKey: .youtubeMusicAutoplayNext)
        try container.encode(youtubeMusicLyrics, forKey: .youtubeMusicLyrics)
        try container.encode(youtubeMusicBackgroundAudio, forKey: .youtubeMusicBackgroundAudio)
        try container.encode(youtubeMusicMaxHistory, forKey: .youtubeMusicMaxHistory)
        try container.encode(youtubeMusicShuffle, forKey: .youtubeMusicShuffle)
        try container.encode(youtubeMusicRepeat, forKey: .youtubeMusicRepeat)
        try container.encode(youtubeMusicPlaybackRate, forKey: .youtubeMusicPlaybackRate)
        try container.encodeIfPresent(youtubeMusicPreferredQualityItag, forKey: .youtubeMusicPreferredQualityItag)
        try container.encode(youtubeMusicPrefetchNext, forKey: .youtubeMusicPrefetchNext)
    }

    public func clamped() -> YouTubeLocalSettings {
        var copy = self
        copy.youtubeMaxRecents = min(max(youtubeMaxRecents, 1), Self.maximumRecents)
        copy.youtubeMusicMaxHistory = min(max(youtubeMusicMaxHistory, 1), Self.maximumHistory)
        if let itag = youtubePreferredQualityItag, !Self.supportedQualityItags.contains(itag) {
            copy.youtubePreferredQualityItag = nil
        }
        if let itag = youtubeMusicPreferredQualityItag, !Self.supportedQualityItags.contains(itag) {
            copy.youtubeMusicPreferredQualityItag = nil
        }
        if !Self.supportedMusicPlaybackRates.contains(youtubeMusicPlaybackRate) {
            copy.youtubeMusicPlaybackRate = 1
        }
        return copy
    }

    public func validate() throws {
        guard (1...Self.maximumRecents).contains(youtubeMaxRecents),
              (1...Self.maximumHistory).contains(youtubeMusicMaxHistory),
              youtubePreferredQualityItag.map(Self.supportedQualityItags.contains) != false,
              youtubeMusicPreferredQualityItag.map(Self.supportedQualityItags.contains) != false,
              Self.supportedMusicPlaybackRates.contains(youtubeMusicPlaybackRate) else {
            throw YouTubeLocalDataError.invalidSettings
        }
    }

    private enum CodingKeys: String, CodingKey {
        case youtubeAutoplayNext
        case youtubeMaxRecents
        case youtubePreferredQualityItag
        case youtubeLiveCaptions
        case youtubeMusicAutoplayNext
        case youtubeMusicLyrics
        case youtubeMusicBackgroundAudio
        case youtubeMusicMaxHistory
        case youtubeMusicShuffle
        case youtubeMusicRepeat
        case youtubeMusicPlaybackRate
        case youtubeMusicPreferredQualityItag
        case youtubeMusicPrefetchNext
    }
}
