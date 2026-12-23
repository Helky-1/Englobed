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

    public static func shouldPauseForBackground(
        isMusicPlayback: Bool,
        isEnabled: Bool,
        isBackgrounded: Bool
    ) -> Bool {
        isBackgrounded && isMusicPlayback && !isEnabled
    }
}
