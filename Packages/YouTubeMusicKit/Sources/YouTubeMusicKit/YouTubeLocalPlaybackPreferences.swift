import Foundation
import YouTubeKit

public struct YouTubeLocalPlaybackPreferences: Codable, Equatable, Sendable {
    public static let supportedPlaybackRates = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
    public static let supportedDVRWindows = [300.0, 900.0]

    public var playbackRate: Double
    public var audioTrack: YouTubePlaybackTrackPreference?
    public var subtitleTrack: YouTubePlaybackTrackPreference?
    public var hasExplicitSubtitlePreference: Bool
    public var subtitlesEnabled: Bool
    public var dvrWindowSeconds: Double?

    public init(
        playbackRate: Double = 1,
        audioTrack: YouTubePlaybackTrackPreference? = nil,
        subtitleTrack: YouTubePlaybackTrackPreference? = nil,
        hasExplicitSubtitlePreference: Bool = false,
        subtitlesEnabled: Bool = false,
        dvrWindowSeconds: Double? = nil
    ) {
        self.playbackRate = playbackRate
        self.audioTrack = audioTrack
        self.subtitleTrack = subtitleTrack
        self.hasExplicitSubtitlePreference = hasExplicitSubtitlePreference
        self.subtitlesEnabled = subtitlesEnabled
        self.dvrWindowSeconds = dvrWindowSeconds
    }

    public func validate() throws {
        guard Self.supportedPlaybackRates.contains(playbackRate),
              audioTrack?.isValid != false,
              subtitleTrack?.isValid != false else {
            throw YouTubeLocalDataError.invalidSettings
        }
        if let dvrWindowSeconds, !Self.supportedDVRWindows.contains(dvrWindowSeconds) {
            throw YouTubeLocalDataError.invalidSettings
        }
        if !hasExplicitSubtitlePreference, subtitlesEnabled || subtitleTrack != nil {
            throw YouTubeLocalDataError.invalidSettings
        }
        if hasExplicitSubtitlePreference, !subtitlesEnabled, subtitleTrack != nil {
            throw YouTubeLocalDataError.invalidSettings
        }
        if hasExplicitSubtitlePreference, subtitlesEnabled, subtitleTrack == nil {
            throw YouTubeLocalDataError.invalidSettings
        }
    }
}
