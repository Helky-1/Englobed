import Foundation
import Testing
@testable import YouTubeMusicKit
import YouTubeKit

/// Identités stables des modèles pour ForEach / scrollTo (règle SwiftUI :
/// jamais `\.offset` pour du contenu dynamique).

@Test func songIdentityIsVideoID() {
    let song = MusicSong(videoID: YouTubeVideoID("dQw4w9WgXcQ")!, title: "Get Lucky")
    #expect(song.id == "dQw4w9WgXcQ")
}

@Test func collectionIdentityIsBrowseID() {
    let collection = MusicCollection(browseID: "MPREb_album1", title: "RAM")
    #expect(collection.id == "MPREb_album1")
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
