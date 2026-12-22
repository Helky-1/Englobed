public enum YouTubePlaybackPolicy: Sendable {
    public static func usesUpNextList(
        isYouTubePlayback: Bool,
        isMusicPlayback: Bool
    ) -> Bool {
        isYouTubePlayback && !isMusicPlayback
    }

    public static func autoplayEnabled(
        isYouTubePlayback: Bool,
        isMusicPlayback: Bool,
        youTubeAutoplay: Bool,
        defaultAutoplay: Bool
    ) -> Bool {
        usesUpNextList(isYouTubePlayback: isYouTubePlayback, isMusicPlayback: isMusicPlayback)
            ? youTubeAutoplay
            : defaultAutoplay
    }

    public static func promptEnabled(
        isYouTubePlayback: Bool,
        isMusicPlayback: Bool,
        nextPrompt: String
    ) -> Bool {
        usesUpNextList(isYouTubePlayback: isYouTubePlayback, isMusicPlayback: isMusicPlayback)
            || nextPrompt != "off"
    }
}
