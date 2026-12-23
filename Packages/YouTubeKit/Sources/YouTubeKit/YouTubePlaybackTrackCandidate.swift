public struct YouTubePlaybackTrackCandidate: Equatable, Sendable {
    public let engineID: Int
    public let preference: YouTubePlaybackTrackPreference

    public init(engineID: Int, preference: YouTubePlaybackTrackPreference) {
        self.engineID = engineID
        self.preference = preference
    }
}
