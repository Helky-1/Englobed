import Foundation
import Testing
@testable import YouTubeMusicKit
import YouTubeKit

/// Identités stables des modèles pour ForEach / scrollTo (règle SwiftUI :
/// jamais `\.offset` pour du contenu dynamique).

@Test func songIdentityFallsBackToVideoID() {
    let song = MusicSong(videoID: YouTubeVideoID("dQw4w9WgXcQ")!, title: "Get Lucky")
    #expect(song.id == "dQw4w9WgXcQ")
}

@Test func songListIdentityDistinguishesRepeatedVideoAndSurvivesCodable() throws {
    let videoID = try #require(YouTubeVideoID("dQw4w9WgXcQ"))
    let first = MusicSong(videoID: videoID, title: "Get Lucky", listItemID: "list-item-1")
    let repeated = MusicSong(videoID: videoID, title: "Get Lucky", listItemID: "list-item-2")

    #expect(first.id == "list-item-1")
    #expect(repeated.id == "list-item-2")
    #expect(first.id != repeated.id)
    #expect(first.videoID == repeated.videoID)

    let decoded = try JSONDecoder().decode(MusicSong.self, from: JSONEncoder().encode(first))
    #expect(decoded == first)
    #expect(decoded.id == "list-item-1")
    #expect(decoded.queueEntryID == first.queueEntryID)
    #expect(decoded.queueEntryID.isEmpty == false)

    let legacy = try JSONDecoder().decode(
        MusicSong.self,
        from: Data(#"{"videoID":"dQw4w9WgXcQ","title":"Get Lucky"}"#.utf8)
    )
    #expect(legacy.listItemID == nil)
    #expect(legacy.id == "dQw4w9WgXcQ")
    #expect(legacy.queueEntryID.isEmpty == false)
}

@Test func songEqualityAndHashingIncludeOccurrenceIdentity() {
    let first = makeLocalSong(1, queueEntryID: "occurrence-1")
    let second = makeLocalSong(1, queueEntryID: "occurrence-2")

    #expect(first.videoID == second.videoID)
    #expect(first != second)
    #expect(Set([first, second]).count == 2)
}

@Test func collectionIdentityIsBrowseID() {
    let collection = MusicCollection(browseID: "MPREb_album1", title: "RAM")
    #expect(collection.id == "MPREb_album1")
}

@Test func collectionDurationRequiresEveryTrackAndCountsDuplicateOccurrences() {
    let first = makeLocalSong(1, queueEntryID: "duplicate-1")
    let duplicate = makeLocalSong(1, queueEntryID: "duplicate-2")
    let last = makeLocalSong(2, queueEntryID: "last")
    let page = MusicCollectionPage(
        title: "Album",
        shelves: [MusicShelf(title: "Tracks", items: [.song(first), .song(duplicate), .song(last)])]
    )

    #expect(page.playbackTracks.map(\.queueEntryID) == ["duplicate-1", "duplicate-2", "last"])
    #expect(page.totalDurationSeconds == 540)

    let unknown = MusicSong(videoID: makeLocalID(3), title: "Unknown duration")
    let incomplete = MusicCollectionPage(
        title: "Album",
        shelves: [MusicShelf(title: "Tracks", items: [.song(first), .song(unknown)])]
    )
    #expect(incomplete.totalDurationSeconds == nil)
    #expect(MusicCollectionPage(title: "Empty", shelves: []).totalDurationSeconds == nil)
}

@Test func shelfIdentityDerivesFromContent() {
    let song = MusicSong(videoID: YouTubeVideoID("dQw4w9WgXcQ")!, title: "Get Lucky")
    let shelf = MusicShelf(title: "Tracks", items: [.song(song)])
    #expect(shelf.id == "Tracks|song:dQw4w9WgXcQ")

    // Stable tant que le contenu ne change pas.
    #expect(shelf.id == shelf.id)

    // Deux rayons différents ont des identités différentes.
    let other = MusicShelf(title: "Tracks", items: [.collection(MusicCollection(browseID: "VL123", title: "Mix"))])
    #expect(other.id != shelf.id)
}

@Test func lyricLineIdentityCombinesTimestampAndText() {
    let synced = LyricLine(startSeconds: 12.5, text: "We're up all night")
    let sameTextLater = LyricLine(startSeconds: 60.0, text: "We're up all night")
    let plain = LyricLine(startSeconds: nil, text: "We're up all night")

    #expect(synced.id != sameTextLater.id)
    #expect(synced.id != plain.id)
    #expect(plain.id.hasPrefix("plain|"))
}
