public enum YouTubeMusicPlaybackPolicy: Sendable {
    public static func shouldFetchLyrics(
        isMusicPlayback: Bool,
        isEnabled: Bool
    ) -> Bool {
        isMusicPlayback && isEnabled
    }

    public static func backgroundAudioEnabled(
        isMusicPlayback: Bool,
        isEnabled: Bool
    ) -> Bool {
        isMusicPlayback && isEnabled
    }
}
