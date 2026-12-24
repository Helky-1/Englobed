import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

private let playlistTestID = "123e4567-e89b-12d3-a456-426614174000"

@Test func playlistCreationNormalizesTitleAndPreservesDuplicateSongOccurrences() throws {
    let playlist = try #require(YouTubeMusicPlaylistPolicy.making(
        title: "  Road trip  ",
        songs: [
            makeLocalSong(1, title: "First", queueEntryID: "shared"),
            makeLocalSong(1, title: "Second", queueEntryID: "shared"),
        ],
        at: 10,
        id: playlistTestID
    ))

    #expect(playlist.title == "Road trip")
    #expect(playlist.songs.map(\.videoID) == [makeLocalID(1), makeLocalID(1)])
    #expect(playlist.songs.map(\.title) == ["First", "Second"])
    #expect(Set(playlist.songs.map(\.queueEntryID)).count == 2)
    #expect(playlist.createdAt == 10)
    #expect(playlist.updatedAt == 10)
    #expect(YouTubeMusicPlaylistPolicy.making(title: " ", at: 10, id: playlistTestID) == nil)
    #expect(YouTubeMusicPlaylistPolicy.making(title: "Mix", at: .nan, id: playlistTestID) == nil)
    #expect(YouTubeMusicPlaylistPolicy.making(title: "Mix", at: 10, id: "invalid") == nil)
}

@Test func addingSongCreatesFreshOccurrenceIdentityAndRemovalIsScoped() throws {
    let playlist = try #require(YouTubeMusicPlaylistPolicy.making(
        title: "Mix",
        songs: [makeLocalSong(1, queueEntryID: "existing")],
        at: 10,
        id: playlistTestID
    ))
    let added = try #require(YouTubeMusicPlaylistPolicy.adding(
        makeLocalSong(1, title: "Duplicate", queueEntryID: "existing"),
        to: playlist.id,
        in: [playlist],
        at: 20
    ))

    #expect(added[0].songs.count == 2)
    #expect(Set(added[0].songs.map(\.queueEntryID)).count == 2)
    #expect(added[0].updatedAt == 20)

    let removed = try #require(YouTubeMusicPlaylistPolicy.removingSong(
        queueEntryID: added[0].songs[1].queueEntryID,
        from: playlist.id,
        in: added,
        at: 30
    ))
    #expect(removed[0].songs.map(\.queueEntryID) == ["existing"])
    #expect(removed[0].updatedAt == 30)
    #expect(YouTubeMusicPlaylistPolicy.removingSong(
        queueEntryID: "missing",
        from: playlist.id,
        in: added,
        at: 30
    ) == nil)
}

@Test func playlistFocusMovesByStableOccurrenceAndPlaylistIDs() {
    let playlist = YouTubeMusicPlaylist(
        id: playlistTestID,
        title: "Mix",
        songs: [
            makeLocalSong(1, queueEntryID: "first"),
            makeLocalSong(2, queueEntryID: "second"),
            makeLocalSong(3, queueEntryID: "third"),
        ],
        createdAt: 1,
        updatedAt: 1
    )

    #expect(YouTubeMusicPlaylistPolicy.focusSongID(afterRemoving: "first", from: playlist) == "second")
    #expect(YouTubeMusicPlaylistPolicy.focusSongID(afterRemoving: "second", from: playlist) == "third")
    #expect(YouTubeMusicPlaylistPolicy.focusSongID(afterRemoving: "third", from: playlist) == "second")

    let playlists = ["a", "b", "c"].map {
        YouTubeMusicPlaylist(id: $0, title: $0, createdAt: 1, updatedAt: 1)
    }
    #expect(YouTubeMusicPlaylistPolicy.focusPlaylistID(afterRemoving: "a", from: playlists) == "b")
    #expect(YouTubeMusicPlaylistPolicy.focusPlaylistID(afterRemoving: "c", from: playlists) == "b")
    #expect(YouTubeMusicPlaylistPolicy.focusPlaylistID(afterRemoving: "missing", from: playlists) == "a")
}

@Test func playlistEqualityIncludesOccurrenceIdentity() {
    let first = YouTubeMusicPlaylist(
        id: playlistTestID,
        title: "Mix",
        songs: [makeLocalSong(1, queueEntryID: "occurrence-1")],
        createdAt: 10,
        updatedAt: 10
    )
    let second = YouTubeMusicPlaylist(
        id: playlistTestID,
        title: "Mix",
        songs: [makeLocalSong(1, queueEntryID: "occurrence-2")],
        createdAt: 10,
        updatedAt: 10
    )

    #expect(first != second)
}

@Test func playlistLimitsAreEnforcedBeforeWriting() throws {
    let playlists = (0..<YouTubeMusicPlaylistPolicy.maximumPlaylists).compactMap { index in
        YouTubeMusicPlaylistPolicy.making(title: "Mix \(index)", at: 1, id: UUID().uuidString)
    }
    let extra = try #require(YouTubeMusicPlaylistPolicy.making(title: "Extra", at: 1, id: UUID().uuidString))
    #expect(playlists.count == YouTubeMusicPlaylistPolicy.maximumPlaylists)
    #expect(YouTubeMusicPlaylistPolicy.appending(extra, to: playlists) == nil)

    let songs = (0..<YouTubeMusicPlaylistPolicy.maximumSongsPerPlaylist).map {
        makeLocalSong($0, queueEntryID: "entry-\($0)")
    }
    let full = try #require(YouTubeMusicPlaylistPolicy.making(title: "Full", songs: songs, at: 1, id: playlistTestID))
    #expect(YouTubeMusicPlaylistPolicy.adding(
        makeLocalSong(1_000),
        to: full.id,
        in: [full],
        at: 2
    ) == nil)
}

@Test func playlistValidationDropsInvalidValuesAndRepairsOccurrenceIDs() {
    let valid = YouTubeMusicPlaylist(
        id: playlistTestID,
        title: "  Valid  ",
        songs: [
            makeLocalSong(1, queueEntryID: "duplicate"),
            makeLocalSong(1, queueEntryID: "duplicate"),
        ],
        createdAt: 10,
        updatedAt: 5
    )
    let invalidID = YouTubeMusicPlaylist(id: "bad", title: "Bad", createdAt: 1, updatedAt: 1)
    let emptyTitle = YouTubeMusicPlaylist(id: UUID().uuidString, title: " ", createdAt: 1, updatedAt: 1)
    let duplicatePlaylist = YouTubeMusicPlaylist(id: playlistTestID, title: "Duplicate", createdAt: 1, updatedAt: 1)

    let validated = YouTubeMusicPlaylistPolicy.validated([valid, invalidID, emptyTitle, duplicatePlaylist])

    #expect(validated.count == 1)
    #expect(validated[0].title == "Valid")
    #expect(validated[0].updatedAt == 10)
    #expect(Set(validated[0].songs.map(\.queueEntryID)).count == 2)
}

@Test func playlistPersistsInSchemaSevenAfterRelaunch() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let playlist = try #require(YouTubeMusicPlaylistPolicy.making(
        title: "Offline",
        songs: [makeLocalSong(1), makeLocalSong(2)],
        at: 10,
        id: playlistTestID
    ))

    _ = try await repository.update { $0.musicPlaylists = [playlist] }
    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()

    #expect(restored.schemaVersion == 7)
    #expect(restored.musicPlaylists == [playlist])
}

@Test func playlistCodableRoundTripPreservesLocalOfflineSongs() throws {
    let playlist = try #require(YouTubeMusicPlaylistPolicy.making(
        title: "Offline",
        songs: [makeLocalSong(1), makeLocalSong(2)],
        at: 10,
        id: playlistTestID
    ))
    let data = try JSONEncoder().encode(playlist)
    let decoded = try JSONDecoder().decode(YouTubeMusicPlaylist.self, from: data)
    #expect(decoded == playlist)
}
