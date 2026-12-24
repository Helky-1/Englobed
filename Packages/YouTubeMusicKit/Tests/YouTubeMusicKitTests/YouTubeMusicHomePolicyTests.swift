import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func homeResumeUsesOnlyResumableMusicHistoryAndAppliesLimit() {
    let entries = [
        YouTubeLocalHistoryEntry(
            metadata: makeLocalMetadata(1, origin: .music),
            firstPlayedAt: 1,
            lastPlayedAt: 8,
            progress: makeLocalProgress(1, updatedAt: 8)
        ),
        YouTubeLocalHistoryEntry(
            metadata: makeLocalMetadata(2, origin: .youtube),
            firstPlayedAt: 1,
            lastPlayedAt: 7,
            progress: makeLocalProgress(2, updatedAt: 7)
        ),
        YouTubeLocalHistoryEntry(
            metadata: makeLocalMetadata(3, origin: .music),
            firstPlayedAt: 1,
            lastPlayedAt: 6
        ),
        YouTubeLocalHistoryEntry(
            metadata: makeLocalMetadata(4, origin: .music),
            firstPlayedAt: 1,
            lastPlayedAt: 5,
            progress: makeLocalProgress(4, updatedAt: 5)
        ),
    ]

    let resumable = YouTubeMusicHomePolicy.resumableHistory(entries, limit: 1)

    #expect(resumable.map(\.videoID) == [makeLocalID(1)])
    #expect(YouTubeMusicHomePolicy.resumableHistory(entries, limit: 0).isEmpty)
}

@Test func homeQuickPicksDeduplicateByVideoIDPreserveOrderAndApplyLimit() {
    let first = makeLocalSong(1, queueEntryID: "first")
    let duplicate = makeLocalSong(1, title: "Duplicate", queueEntryID: "duplicate")
    let second = makeLocalSong(2, queueEntryID: "second")
    let third = makeLocalSong(3, queueEntryID: "third")
    let shelves = [
        MusicShelf(title: "One", items: [.song(first), .song(duplicate)]),
        MusicShelf(title: "Two", items: [.song(second), .song(third)]),
    ]

    let picks = YouTubeMusicHomePolicy.quickPicks(from: shelves, limit: 2)

    #expect(picks.map(\.queueEntryID) == ["first", "second"])
    #expect(YouTubeMusicHomePolicy.quickPicks(from: shelves, limit: 0).isEmpty)
}

@Test func homeCollectionShelvesKeepOnlyNonEmptyCollectionRails() {
    let collection = MusicCollection(
        browseID: "MPREb_album",
        title: "Album",
        kind: .album
    )
    let shelves = [
        MusicShelf(title: "Empty", items: []),
        MusicShelf(title: "Songs", items: [.song(makeLocalSong(1))]),
        MusicShelf(
            title: "Albums",
            strapline: "New releases",
            items: [.collection(collection), .song(makeLocalSong(2))]
        ),
    ]

    let result = YouTubeMusicHomePolicy.collectionShelves(from: shelves)

    #expect(result.count == 1)
    #expect(result.first?.title == "Albums")
    #expect(result.first?.strapline == "New releases")
    #expect(result.first?.collections == [collection])
    #expect(result.first?.songs.isEmpty == true)
}
