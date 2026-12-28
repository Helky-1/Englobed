enum PlayerFocus: Hashable {
    case surface, bar, play, previous, back, forward, tracks, audio, chapters, skip, sponsorBlockSkip, next
    case cancelAutoplay
    case keepWatching, stop, sync, episodes, stats, quality, lyrics, anime, speed, liveEdge, channel, chat
    case youTubeInfo
    case nextItem(String)
}

enum PlayerPanel: Hashable {
    case tracks, audio, chapters, sync, episodes, quality, lyrics, speed, anime, youTubeInfo
}
