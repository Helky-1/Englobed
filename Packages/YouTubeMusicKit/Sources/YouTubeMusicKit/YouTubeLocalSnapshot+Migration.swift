import Foundation
import YouTubeKit

extension YouTubeLocalSnapshot {
    mutating func migrateToSchema9() {
        guard schemaVersion == 8 else { return }
        schemaVersion = 9
        savedCollections = []
    }

    mutating func migrateToSchema8() {
        guard schemaVersion == 7 else { return }
        schemaVersion = 8
        contentFilters = .empty
    }

    mutating func migrateToSchema7() {
        guard schemaVersion == 6 else { return }
        schemaVersion = 7
        settings.youtubeMusicPrefetchNext = false
    }

    mutating func migrateToSchema6() {
        guard schemaVersion == 5 else { return }
        schemaVersion = 6
        musicPlaylists = []
    }

    mutating func migrateToSchema5() {
        guard schemaVersion == 4 else { return }
        schemaVersion = 5
    }

    mutating func migrateToSchema4() {
        guard schemaVersion == 3 else { return }
        schemaVersion = 4
    }

    mutating func migrateToSchema3() {
        guard schemaVersion == 2 else { return }
        schemaVersion = 3
    }

    mutating func migrateToSchema2() {
        guard schemaVersion == 1 else { return }
        var candidates: [YouTubeLocalHistoryEntry] = []

        for videoID in recents {
            candidates.append(YouTubeLocalHistoryEntry(
                metadata: YouTubeLocalVideoMetadata(videoID: videoID),
                firstPlayedAt: 0,
                lastPlayedAt: 0
            ))
        }

        for key in progress.keys.sorted() {
            guard let videoID = YouTubeVideoID(key),
                  let value = progress[key],
                  value.updatedAt.isFinite,
                  value.updatedAt >= 0 else {
                continue
            }
            candidates.append(YouTubeLocalHistoryEntry(
                metadata: YouTubeLocalVideoMetadata(videoID: videoID),
                firstPlayedAt: value.updatedAt,
                lastPlayedAt: value.updatedAt,
                progress: value
            ))
        }

        let songs = [musicQueue.current].compactMap { $0 } + musicQueue.history
        for song in songs {
            let channelID = song.artistBrowseIDs.compactMap(YouTubeChannelID.init).first
            candidates.append(YouTubeLocalHistoryEntry(
                metadata: YouTubeLocalVideoMetadata(
                    videoID: song.videoID,
                    title: song.title,
                    channelName: song.artistsText.isEmpty ? nil : song.artistsText,
                    channelID: channelID,
                    thumbnailURL: song.thumbnailURL,
                    durationSeconds: song.durationSeconds,
                    origin: .music
                ),
                firstPlayedAt: 0,
                lastPlayedAt: 0
            ))
        }

        history = YouTubeLocalHistoryPolicy.merging(candidates, into: history)
        schemaVersion = 2
    }
}
