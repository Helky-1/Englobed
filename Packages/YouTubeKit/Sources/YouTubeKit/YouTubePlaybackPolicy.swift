public enum YouTubeFinishAction: Equatable, Sendable {
    case playNext
    case waitForCountdown
    case stay
    case close
}

public enum YouTubePlaybackPolicy: Sendable {
    public static func usesRoadmapUpNext(
        isYouTubePlayback: Bool,
        isMusicPlayback: Bool,
        isLive: Bool,
        legacyPlayer: Bool
    ) -> Bool {
        isYouTubePlayback && !isMusicPlayback && !isLive && !legacyPlayer
    }

    public static func finishAction(
        autoplayEnabled: Bool,
        hasNext: Bool,
        countdownRunning: Bool,
        cancelled: Bool
    ) -> YouTubeFinishAction {
        if cancelled, autoplayEnabled, hasNext { return .stay }
        guard autoplayEnabled, hasNext else { return .close }
        return countdownRunning ? .waitForCountdown : .playNext
    }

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
        musicAutoplay: Bool,
        defaultAutoplay: Bool
    ) -> Bool {
        if isMusicPlayback { return musicAutoplay }
        return usesUpNextList(
            isYouTubePlayback: isYouTubePlayback,
            isMusicPlayback: isMusicPlayback
        ) ? youTubeAutoplay : defaultAutoplay
    }

    public static func promptEnabled(
        isYouTubePlayback: Bool,
        isMusicPlayback: Bool,
        nextPrompt: String,
        musicAutoplay: Bool
    ) -> Bool {
        if usesUpNextList(isYouTubePlayback: isYouTubePlayback, isMusicPlayback: isMusicPlayback) {
            return true
        }
        if isMusicPlayback { return musicAutoplay }
        return nextPrompt != "off"
    }

    public static func clients(
        _ clients: [YouTubeClientProfile],
        excluding excludedNames: [String]
    ) -> [YouTubeClientProfile] {
        clients.filter { !excludedNames.contains($0.name) }
    }

    public static func failoverExclusions(
        failedClientNames: [String],
        currentClientName: String,
        clientCount: Int,
        isAutomatic: Bool
    ) -> [String] {
        var excluded = failedClientNames
        if !isAutomatic, excluded.count >= clientCount {
            excluded = []
        }
        if !currentClientName.isEmpty, !excluded.contains(currentClientName) {
            excluded.append(currentClientName)
        }
        return excluded
    }

    public static func maximumHeight(forItag itag: Int) -> Int? {
        switch itag {
        case 137: return 1080
        case 136: return 720
        case 135: return 480
        case 134: return 360
        case 133: return 240
        case 160: return 144
        default: return nil
        }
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
        return highestProgressiveFormat(in: capped)
    }

    public static func progressiveFormat(
        in formats: [YouTubeProgressiveFormat],
        maximumHeight: Int
    ) -> YouTubeProgressiveFormat? {
        let capped = formats.filter { format in
            guard let height = format.height else { return false }
            return height > 0 && height <= maximumHeight
        }
        guard !capped.isEmpty else { return nil }
        return highestProgressiveFormat(in: capped)
    }

    public static func qualityOption(
        in options: [YouTubeQualityOption],
        maximumHeight: Int
    ) -> YouTubeQualityOption? {
        let capped = options.filter { option in
            guard let height = option.height else { return false }
            return height > 0 && height <= maximumHeight
        }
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

    public static func visibleQualityOptions(
        in options: [YouTubeQualityOption],
        maximumHeight: Int = 1080
    ) -> [YouTubeQualityOption] {
        var bestByHeight: [Int: YouTubeQualityOption] = [:]
        for option in options {
            guard let height = option.height, height > 0, height <= maximumHeight else { continue }
            if let current = bestByHeight[height] {
                if (option.bitrate ?? 0) > (current.bitrate ?? 0) {
                    bestByHeight[height] = option
                }
            } else {
                bestByHeight[height] = option
            }
        }
        return bestByHeight.values.sorted { lhs, rhs in
            let lhsHeight = lhs.height ?? 0
            let rhsHeight = rhs.height ?? 0
            if lhsHeight != rhsHeight { return lhsHeight > rhsHeight }
            if (lhs.bitrate ?? 0) != (rhs.bitrate ?? 0) {
                return (lhs.bitrate ?? 0) > (rhs.bitrate ?? 0)
            }
            return lhs.id < rhs.id
        }
    }

    private static func highestProgressiveFormat(
        in formats: [YouTubeProgressiveFormat]
    ) -> YouTubeProgressiveFormat? {
        formats.enumerated().sorted { lhs, rhs in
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
