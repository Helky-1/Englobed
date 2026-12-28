import Foundation
import YouTubeKit

public struct MusicWatchQueuePage: Equatable, Sendable {
    public var songs: [MusicSong]
    public var continuation: String?
    public var seenTokens: Set<String>

    public init(
        songs: [MusicSong],
        continuation: String? = nil,
        seenTokens: Set<String> = []
    ) {
        self.songs = songs
        self.continuation = continuation
        self.seenTokens = seenTokens
    }
}

public struct YouTubeMusicRadioState: Equatable, Sendable {
    public let seedVideoID: YouTubeVideoID
    public fileprivate(set) var continuation: String?
    public fileprivate(set) var seenVideoIDs: Set<String>
    public fileprivate(set) var seenTokens: Set<String>

    public init(seedVideoID: YouTubeVideoID, page: MusicWatchQueuePage) {
        self.seedVideoID = seedVideoID
        continuation = page.continuation
        seenVideoIDs = Set(page.songs.map { $0.videoID.rawValue })
        seenTokens = page.seenTokens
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
    public static let reloadThreshold = 5
    public static let maximumQueuedSongs = 100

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
            continuation: next.continuation,
            seenTokens: current.seenTokens.union(next.seenTokens)
        )
    }

    public static func shouldReload(
        queueCount: Int,
        continuation: String?,
        isLoading: Bool
    ) -> Bool {
        guard !isLoading,
              (0...reloadThreshold).contains(queueCount),
              let continuation,
              !continuation.isEmpty,
              continuation.count <= maximumTokenCharacters else { return false }
        return true
    }

    public static func acceptsReload(
        currentSeedVideoID: YouTubeVideoID?,
        expectedSeedVideoID: YouTubeVideoID,
        currentContinuation: String?,
        expectedContinuation: String,
        currentGeneration: UInt64,
        expectedGeneration: UInt64,
        isCancelled: Bool
    ) -> Bool {
        !isCancelled
            && currentGeneration == expectedGeneration
            && currentSeedVideoID == expectedSeedVideoID
            && currentContinuation == expectedContinuation
    }

    public static func shouldAutomaticallyAdvance(
        isRadio: Bool,
        globalAutoplay: Bool
    ) -> Bool {
        isRadio || globalAutoplay
    }

    public static func appending(
        _ page: MusicWatchQueuePage,
        to state: YouTubeMusicRadioState,
        queue: [MusicSong],
        maximumCount: Int? = nil
    ) -> (state: YouTubeMusicRadioState, queue: [MusicSong]) {
        var updated = state
        updated.continuation = page.continuation
        updated.seenTokens.formUnion(page.seenTokens)

        var seen = updated.seenVideoIDs
        seen.formUnion(queue.map { $0.videoID.rawValue })
        var added: [MusicSong] = []
        for song in page.songs {
            if seen.insert(song.videoID.rawValue).inserted {
                added.append(song)
            }
        }
        updated.seenVideoIDs = seen
        let maximum = min(max(1, maximumCount ?? maximumQueuedSongs), maximumSongsLimit)
        return (updated, Array((queue + added).prefix(maximum)))
    }
}
