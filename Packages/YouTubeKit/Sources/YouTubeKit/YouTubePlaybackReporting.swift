public protocol YouTubePlaybackReporting: Sendable {
    func record(_ attempt: YouTubePlaybackAttempt)
}
