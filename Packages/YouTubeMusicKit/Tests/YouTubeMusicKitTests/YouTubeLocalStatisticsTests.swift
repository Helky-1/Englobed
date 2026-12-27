import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func statisticsRankHistoryAndFavoritesAndBuildBoundedMixes() throws {
    let history = [
        makeStatisticsHistory(1, at: 100, artist: "Alpha"),
        makeStatisticsHistory(2, at: 200, artist: "Beta"),
        makeStatisticsHistory(3, at: 300, origin: .youtube, artist: "Alpha"),
    ]
    let favorites = MusicFavorites(songs: [
        makeStatisticsFavorite(1, artist: "Alpha"),
        makeStatisticsFavorite(4, artist: "Gamma"),
    ])

    let statistics = YouTubeLocalStatisticsPolicy.make(history: history, favorites: favorites)

    #expect(statistics.topSongs.map(\.song.videoID) == [makeLocalID(1), makeLocalID(2), makeLocalID(4)])
    #expect(statistics.topSongs.map(\.score) == [5, 2, 2])
    #expect(statistics.topSongs.first?.isFavorite == true)
    #expect(statistics.topSongs.allSatisfy { $0.song.queueEntryID == "statistics-\($0.song.videoID.rawValue)" })
    #expect(statistics.topArtists.map(\.name) == ["Alpha", "Beta", "Gamma"])
    #expect(statistics.topArtists.map(\.songCount) == [1, 1, 1])
    #expect(statistics.mixes.count == 5)

    let historyMix = try #require(statistics.mixes.first { $0.kind == .history })
    let favoritesMix = try #require(statistics.mixes.first { $0.kind == .favorites })
    #expect(historyMix.songs.map(\.videoID) == [makeLocalID(2), makeLocalID(1)])
    #expect(favoritesMix.songs.map(\.videoID) == [makeLocalID(1), makeLocalID(4)])
    #expect(statistics.mixes.allSatisfy { mix in
        mix.songs.allSatisfy { $0.videoID != makeLocalID(3) }
    })
}

@Test func statisticsAggregateArtistsAndLimitTopAndMixCounts() throws {
    let history = (1...30).map { value in
        makeStatisticsHistory(value, at: TimeInterval(value), artist: "Alpha")
    }

    let statistics = YouTubeLocalStatisticsPolicy.make(
        history: history,
        favorites: MusicFavorites()
    )

    #expect(statistics.topSongs.count == YouTubeLocalStatisticsPolicy.maximumTopCount)
    #expect(statistics.topArtists.count == 1)
    #expect(statistics.topArtists.first?.songCount == 30)
    #expect(statistics.topArtists.first?.score == 465)
    let historyMix = try #require(statistics.mixes.first { $0.kind == .history })
    let artistMix = try #require(statistics.mixes.first { $0.kind == .artist("Alpha") })
    #expect(historyMix.songs.count == YouTubeLocalStatisticsPolicy.maximumMixSongs)
    #expect(artistMix.songs.count == YouTubeLocalStatisticsPolicy.maximumMixSongs)
    #expect(Set(historyMix.songs.map(\.queueEntryID)).count == historyMix.songs.count)
}

@Test func statisticsMergeFavoriteMetadataWithoutDuplicatingSongs() throws {
    let history = [makeStatisticsHistory(1, at: 10, artist: "History Artist")]
    let favorite = MusicSong(
        videoID: makeLocalID(1),
        title: "Favorite title",
        artists: ["Favorite Artist"],
        album: "Favorite album",
        artistBrowseIDs: [makeLocalChannelID(1).rawValue],
        queueEntryID: "original-favorite-entry"
    )

    let statistics = YouTubeLocalStatisticsPolicy.make(
        history: history,
        favorites: MusicFavorites(songs: [favorite])
    )

    #expect(statistics.topSongs.count == 1)
    #expect(statistics.topSongs[0].song.title == "Favorite title")
    #expect(statistics.topSongs[0].song.artists == ["Favorite Artist"])
    #expect(statistics.topSongs[0].song.album == "Favorite album")
    #expect(statistics.topSongs[0].song.queueEntryID == "statistics-\(makeLocalID(1).rawValue)")
    #expect(statistics.topArtists.map(\.name) == ["Favorite Artist"])
    #expect(statistics.mixes.filter { $0.kind == .history }.count == 1)
    #expect(statistics.mixes.filter { $0.kind == .favorites }.count == 1)
}

@Test func statisticsEmptyAndInvalidOrNonMusicHistoryProduceNoRows() {
    let empty = YouTubeLocalStatisticsPolicy.make(history: [], favorites: MusicFavorites())
    #expect(empty.isEmpty)
    #expect(empty.mixes.isEmpty)

    let invalid = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1, origin: .music),
        firstPlayedAt: -1,
        lastPlayedAt: -1
    )
    let youtube = makeStatisticsHistory(2, at: 10, origin: .youtube)
    let result = YouTubeLocalStatisticsPolicy.make(
        history: [invalid, youtube],
        favorites: MusicFavorites()
    )
    #expect(result.isEmpty)
}

@Test func clearMusicStatisticsSourcesPreservesYouTubeHistoryQueuesAndPlaylists() throws {
    var snapshot = makeLocalSnapshot()
    let queue = snapshot.musicQueue
    let playlists = snapshot.musicPlaylists
    snapshot.history = [
        makeStatisticsHistory(1, at: 10, origin: .music),
        makeStatisticsHistory(2, at: 20, origin: .youtube),
    ]
    snapshot.favorites = MusicFavorites(songs: [makeStatisticsFavorite(3)])

    snapshot.clearMusicStatisticsSources()

    #expect(snapshot.history.map(\.videoID) == [makeLocalID(2)])
    #expect(snapshot.favorites.isEmpty)
    #expect(snapshot.musicQueue == queue)
    #expect(snapshot.musicPlaylists == playlists)
    #expect(snapshot.schemaVersion == 9)
    #expect(YouTubeLocalStatisticsPolicy.make(
        history: snapshot.history,
        favorites: snapshot.favorites
    ).isEmpty)
    #expect(try snapshot.validated().history.map(\.videoID) == [makeLocalID(2)])
}

private func makeStatisticsHistory(
    _ value: Int,
    at date: TimeInterval,
    origin: YouTubeLocalPlaybackOrigin = .music,
    artist: String = "Artist"
) -> YouTubeLocalHistoryEntry {
    let metadata = YouTubeLocalVideoMetadata(
        videoID: makeLocalID(value),
        title: "Song \(value)",
        channelName: artist,
        channelID: makeLocalChannelID(value),
        durationSeconds: 180,
        origin: origin
    )
    return YouTubeLocalHistoryEntry(
        metadata: metadata,
        firstPlayedAt: date,
        lastPlayedAt: date
    )
}

private func makeStatisticsFavorite(
    _ value: Int,
    artist: String = "Artist"
) -> MusicSong {
    MusicSong(
        videoID: makeLocalID(value),
        title: "Song \(value)",
        artists: [artist],
        artistBrowseIDs: [makeLocalChannelID(value).rawValue],
        durationSeconds: 180,
        queueEntryID: "favorite-\(value)"
    )
}
