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

    public static func automaticProgressiveFormat(
        in formats: [YouTubeProgressiveFormat],
        maximumHeight: Int = 720
    ) -> YouTubeProgressiveFormat? {
        let capped = formats.filter { format in
            guard let height = format.height else { return false }
            return height > 0 && height <= maximumHeight
        }
        guard !capped.isEmpty else { return formats.first }
        return capped.enumerated().sorted { lhs, rhs in
            let lhsHeight = lhs.element.height ?? 0
            let rhsHeight = rhs.element.height ?? 0
            if lhsHeight != rhsHeight { return lhsHeight > rhsHeight }
            let lhsBitrate = lhs.element.bitrate ?? 0
            let rhsBitrate = rhs.element.bitrate ?? 0
            if lhsBitrate != rhsBitrate { return lhsBitrate > rhsBitrate }
            return lhs.offset < rhs.offset
        }.first?.element
    }
}
