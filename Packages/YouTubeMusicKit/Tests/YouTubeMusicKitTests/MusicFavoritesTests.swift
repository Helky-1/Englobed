import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func musicSongCodableRoundTripPreservesMetadata() throws {
    let song = MusicSong(
        videoID: YouTubeVideoID("dQw4w9WgXcQ")!,
        title: "Get Lucky",
        artists: ["Daft Punk", "Pharrell Williams"],
        album: "Random Access Memories",
        albumBrowseID: "MPREb_album",
        artistBrowseIDs: ["MPREb_artist"],
        durationSeconds: 248,
        thumbnailURL: "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
    )

    let data = try JSONEncoder().encode(song)
    let decoded = try JSONDecoder().decode(MusicSong.self, from: data)
    let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

    #expect(decoded == song)
    #expect(object?["videoID"] as? String == "dQw4w9WgXcQ")
}

@Test func musicSongCodableRejectsInvalidVideoID() {
    let data = Data(#"{"videoID":"invalid","title":"Bad ID"}"#.utf8)

    do {
        _ = try JSONDecoder().decode(MusicSong.self, from: data)
        Issue.record("Expected decoding to fail")
    } catch {
        #expect(error is DecodingError)
    }
}

@Test func favoritesToggleAddsMostRecentFirstAndRemoves() {
    let first = makeSong("dQw4w9WgXcQ", title: "First")
    let second = makeSong("IVT3FcNtH1A", title: "Second")
    var favorites = MusicFavorites()

    favorites.toggle(first)
    favorites.toggle(second)

    #expect(favorites.songs.map(\.id) == [second.id, first.id])
    #expect(favorites.contains(first))

    favorites.toggle(first)
    #expect(favorites.songs.map(\.id) == [second.id])
    #expect(!favorites.contains(first))

    favorites.toggle(first)
    #expect(favorites.songs.map(\.id) == [first.id, second.id])
}

@Test func favoritesInitDeduplicatesPreservingFirstMetadata() {
    let original = makeSong("dQw4w9WgXcQ", title: "Original")
    let duplicate = makeSong("dQw4w9WgXcQ", title: "Duplicate")
    let other = makeSong("IVT3FcNtH1A", title: "Other")

    let favorites = MusicFavorites(songs: [original, duplicate, other])

    #expect(favorites.songs.map(\.id) == [original.id, other.id])
    #expect(favorites.songs[0].title == "Original")
}

@Test func favoritesCodableRoundTrip() throws {
    var favorites = MusicFavorites()
    favorites.toggle(makeSong("dQw4w9WgXcQ", title: "First"))
    favorites.toggle(makeSong("IVT3FcNtH1A", title: "Second"))

    let data = try JSONEncoder().encode(favorites)
    let decoded = try JSONDecoder().decode(MusicFavorites.self, from: data)

    #expect(decoded == favorites)
}

private func makeSong(_ rawID: String, title: String) -> MusicSong {
    MusicSong(videoID: YouTubeVideoID(rawID)!, title: title)
}
