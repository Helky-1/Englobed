import Foundation

public struct MusicWatchQueuePage: Equatable, Sendable {
    public var songs: [MusicSong]
    public var continuation: String?

    public init(songs: [MusicSong], continuation: String? = nil) {
        self.songs = songs
        self.continuation = continuation
    }
}

public enum YouTubeMusicPrefetchPolicy: Sendable {
    public static func shouldPrefetch(
        isEnabled: Bool,
        isMusicPlayback: Bool,
        isPlayable: Bool,
        locationType: String?,
        candidateQueueEntryID: String?,
        currentQueueEntryID: String?
    ) -> Bool {
        guard isEnabled, isMusicPlayback, isPlayable, locationType != "Virtual",
              let candidateQueueEntryID,
              !candidateQueueEntryID.isEmpty else { return false }
        return candidateQueueEntryID != currentQueueEntryID
    }
}

public enum YouTubeMusicRadioPolicy: Sendable {
    public static let defaultMaximumSongs = 100
    public static let defaultMaximumContinuationPages = 2
    public static let maximumSongsLimit = 250
    public static let maximumContinuationPageLimit = 5
    public static let maximumTokenCharacters = 4_096

    public static func normalizedMaximumSongs(_ value: Int) -> Int {
        min(max(1, value), maximumSongsLimit)
    }

    public static func normalizedMaximumPages(_ value: Int) -> Int {
        min(max(0, value), maximumContinuationPageLimit)
    }

    public static func shouldContinue(
        pageCount: Int,
        songCount: Int,
        maximumSongs: Int,
        maximumContinuationPages: Int,
        token: String?,
        seenTokens: Set<String>
    ) -> Bool {
        guard pageCount < normalizedMaximumPages(maximumContinuationPages),
              songCount < normalizedMaximumSongs(maximumSongs),
              let token,
              !token.isEmpty,
              token.count <= maximumTokenCharacters,
              !seenTokens.contains(token) else { return false }
        return true
    }

    public static func appending(
        _ current: MusicWatchQueuePage,
        _ next: MusicWatchQueuePage,
        maximumSongs: Int
    ) -> MusicWatchQueuePage {
        var seen: Set<String> = []
        let songs = (current.songs + next.songs).filter { song in
            seen.insert(song.videoID.rawValue).inserted
        }
        return MusicWatchQueuePage(
            songs: Array(songs.prefix(normalizedMaximumSongs(maximumSongs))),
            continuation: next.continuation
        )
    }
}
