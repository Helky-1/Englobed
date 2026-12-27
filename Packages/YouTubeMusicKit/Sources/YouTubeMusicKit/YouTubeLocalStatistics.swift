import Foundation
import YouTubeKit

public enum YouTubeLocalMixKind: Equatable, Sendable {
    case history
    case favorites
    case artist(String)
}

public struct YouTubeLocalMix: Equatable, Sendable, Identifiable {
    public let kind: YouTubeLocalMixKind
    public let songs: [MusicSong]

    public var id: String {
        switch kind {
        case .history: return "history"
        case .favorites: return "favorites"
        case .artist(let name): return "artist:\(name)"
        }
    }

    public init(kind: YouTubeLocalMixKind, songs: [MusicSong]) {
        self.kind = kind
        self.songs = songs
    }
}

public struct YouTubeLocalSongStatistic: Equatable, Sendable, Identifiable {
    public let song: MusicSong
    public let score: Int
    public let lastPlayedAt: TimeInterval
    public let isFavorite: Bool

    public var id: String { song.videoID.rawValue }

    public init(song: MusicSong, score: Int, lastPlayedAt: TimeInterval, isFavorite: Bool) {
        self.song = song
        self.score = score
        self.lastPlayedAt = lastPlayedAt
        self.isFavorite = isFavorite
    }
}

public struct YouTubeLocalArtistStatistic: Equatable, Sendable, Identifiable {
    public let name: String
    public let browseID: String?
    public let score: Int
    public let songCount: Int
    public let lastPlayedAt: TimeInterval

    public var id: String { "artist:\(name)" }

    public init(
        name: String,
        browseID: String?,
        score: Int,
        songCount: Int,
        lastPlayedAt: TimeInterval
    ) {
        self.name = name
        self.browseID = browseID
        self.score = score
        self.songCount = songCount
        self.lastPlayedAt = lastPlayedAt
    }
}

public struct YouTubeLocalStatistics: Equatable, Sendable {
    public let topSongs: [YouTubeLocalSongStatistic]
    public let topArtists: [YouTubeLocalArtistStatistic]
    public let mixes: [YouTubeLocalMix]

    public var isEmpty: Bool {
        topSongs.isEmpty && topArtists.isEmpty && mixes.isEmpty
    }

    public init(
        topSongs: [YouTubeLocalSongStatistic],
        topArtists: [YouTubeLocalArtistStatistic],
        mixes: [YouTubeLocalMix]
    ) {
        self.topSongs = topSongs
        self.topArtists = topArtists
        self.mixes = mixes
    }
}

public enum YouTubeLocalStatisticsPolicy: Sendable {
    public static let maximumInputCount = 500
    public static let maximumTopCount = 10
    public static let maximumMixSongs = 25
    public static let maximumArtistMixes = 3

    private struct RankedSong {
        var song: MusicSong
        var score: Int
        var lastPlayedAt: TimeInterval
        var isFavorite: Bool
    }

    private struct ArtistAccumulator {
        var name: String
        var browseID: String?
        var score: Int
        var songCount: Int
        var lastPlayedAt: TimeInterval
    }

    public static func make(
        history: [YouTubeLocalHistoryEntry],
        favorites: MusicFavorites
    ) -> YouTubeLocalStatistics {
        let musicHistory = history.filter { $0.metadata.origin == .music }
        let entries = Array(
            YouTubeLocalHistoryPolicy.merging([], into: musicHistory)
                .prefix(maximumInputCount)
        )
        var ranked: [YouTubeVideoID: RankedSong] = [:]

        for (index, entry) in entries.enumerated() {
            ranked[entry.videoID] = RankedSong(
                song: song(for: entry.metadata),
                score: entries.count - index,
                lastPlayedAt: entry.lastPlayedAt,
                isFavorite: false
            )
        }

        let favoriteSongs = Array(favorites.songs.prefix(maximumInputCount))
        for (index, favorite) in favoriteSongs.enumerated() {
            let boost = 2 * (favoriteSongs.count - index)
            if var current = ranked[favorite.videoID] {
                current.score += boost
                current.isFavorite = true
                current.song = merging(favorite, into: current.song)
                ranked[favorite.videoID] = current
            } else {
                ranked[favorite.videoID] = RankedSong(
                    song: stable(favorite),
                    score: boost,
                    lastPlayedAt: 0,
                    isFavorite: true
                )
            }
        }

        let songs = ranked.values.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.lastPlayedAt != rhs.lastPlayedAt { return lhs.lastPlayedAt > rhs.lastPlayedAt }
            let lhsTitle = lhs.song.title.lowercased()
            let rhsTitle = rhs.song.title.lowercased()
            if lhsTitle != rhsTitle { return lhsTitle < rhsTitle }
            return lhs.song.videoID.rawValue < rhs.song.videoID.rawValue
        }
        let artists = artists(for: songs)
        let topSongs = songs.prefix(maximumTopCount).map { ranked in
            YouTubeLocalSongStatistic(
                song: ranked.song,
                score: ranked.score,
                lastPlayedAt: ranked.lastPlayedAt,
                isFavorite: ranked.isFavorite
            )
        }
        let topArtists = artists.prefix(maximumTopCount).map { artist in
            YouTubeLocalArtistStatistic(
                name: artist.name,
                browseID: artist.browseID,
                score: artist.score,
                songCount: artist.songCount,
                lastPlayedAt: artist.lastPlayedAt
            )
        }

        return YouTubeLocalStatistics(
            topSongs: Array(topSongs),
            topArtists: Array(topArtists),
            mixes: mixes(
                entries: entries,
                favorites: favoriteSongs,
                ranked: ranked,
                songs: songs,
                artists: artists
            )
        )
    }

    private static func song(for metadata: YouTubeLocalVideoMetadata) -> MusicSong {
        MusicSong(
            videoID: metadata.videoID,
            title: metadata.title ?? metadata.videoID.rawValue,
            artists: metadata.channelName.map { [$0] } ?? [],
            artistBrowseIDs: metadata.channelID.map { [$0.rawValue] } ?? [],
            durationSeconds: metadata.durationSeconds,
            thumbnailURL: metadata.thumbnailURL,
            queueEntryID: "statistics-\(metadata.videoID.rawValue)"
        )
    }

    private static func stable(_ song: MusicSong) -> MusicSong {
        MusicSong(
            videoID: song.videoID,
            title: song.title,
            artists: song.artists,
            album: song.album,
            albumBrowseID: song.albumBrowseID,
            artistBrowseIDs: song.artistBrowseIDs,
            durationSeconds: song.durationSeconds,
            thumbnailURL: song.thumbnailURL,
            listItemID: song.listItemID,
            queueEntryID: "statistics-\(song.videoID.rawValue)"
        )
    }

    private static func merging(_ favorite: MusicSong, into current: MusicSong) -> MusicSong {
        let favoriteTitle = favorite.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return MusicSong(
            videoID: current.videoID,
            title: favoriteTitle.isEmpty ? current.title : favorite.title,
            artists: favorite.artists.isEmpty ? current.artists : favorite.artists,
            album: favorite.album ?? current.album,
            albumBrowseID: favorite.albumBrowseID ?? current.albumBrowseID,
            artistBrowseIDs: favorite.artistBrowseIDs.isEmpty
                ? current.artistBrowseIDs
                : favorite.artistBrowseIDs,
            durationSeconds: favorite.durationSeconds ?? current.durationSeconds,
            thumbnailURL: favorite.thumbnailURL ?? current.thumbnailURL,
            listItemID: favorite.listItemID ?? current.listItemID,
            queueEntryID: current.queueEntryID
        )
    }

    private static func artists(for songs: [RankedSong]) -> [ArtistAccumulator] {
        var accumulators: [String: ArtistAccumulator] = [:]
        for ranked in songs {
            var seen: Set<String> = []
            for (index, rawName) in ranked.song.artists.enumerated() {
                let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                let key = name.lowercased()
                guard seen.insert(key).inserted else { continue }
                let browseID = ranked.song.artistBrowseIDs.indices.contains(index)
                    ? ranked.song.artistBrowseIDs[index]
                    : nil
                if var current = accumulators[key] {
                    current.score += ranked.score
                    current.songCount += 1
                    current.lastPlayedAt = max(current.lastPlayedAt, ranked.lastPlayedAt)
                    if current.browseID == nil { current.browseID = browseID }
                    accumulators[key] = current
                } else {
                    accumulators[key] = ArtistAccumulator(
                        name: name,
                        browseID: browseID,
                        score: ranked.score,
                        songCount: 1,
                        lastPlayedAt: ranked.lastPlayedAt
                    )
                }
            }
        }
        return accumulators.values.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.lastPlayedAt != rhs.lastPlayedAt { return lhs.lastPlayedAt > rhs.lastPlayedAt }
            return lhs.name.lowercased() < rhs.name.lowercased()
        }
    }

    private static func mixes(
        entries: [YouTubeLocalHistoryEntry],
        favorites: [MusicSong],
        ranked: [YouTubeVideoID: RankedSong],
        songs: [RankedSong],
        artists: [ArtistAccumulator]
    ) -> [YouTubeLocalMix] {
        var result: [YouTubeLocalMix] = []
        let historySongs = Array(entries.compactMap { ranked[$0.videoID]?.song }.prefix(maximumMixSongs))
        if !historySongs.isEmpty {
            result.append(YouTubeLocalMix(kind: .history, songs: historySongs))
        }
        let favoriteMixSongs = Array(favorites.map { ranked[$0.videoID]?.song ?? stable($0) }.prefix(maximumMixSongs))
        if !favoriteMixSongs.isEmpty {
            result.append(YouTubeLocalMix(kind: .favorites, songs: favoriteMixSongs))
        }
        for artist in artists.prefix(maximumArtistMixes) {
            let artistSongs = Array(songs.filter { ranked in
                ranked.song.artists.contains { rawName in
                    rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        == artist.name.lowercased()
                }
            }.prefix(maximumMixSongs).map { $0.song })
            if !artistSongs.isEmpty {
                result.append(YouTubeLocalMix(kind: .artist(artist.name), songs: artistSongs))
            }
        }
        return result
    }
}
