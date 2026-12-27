import Foundation
import Testing
@testable import YouTubeMusicKit

@Test func savedCollectionValidationPreservesRouteFieldsAndDropsQueryThumbnail() throws {
    let entry = YouTubeMusicSavedCollection(
        browseID: "MPREb_album",
        title: "Album",
        kind: .album,
        params: "params%3D%3D",
        subtitle: "Subtitle",
        thumbnailURL: "https://i.ytimg.com/art.jpg?width=300",
        addedAt: 12
    )

    let validated = try entry.validated()

    #expect(validated.thumbnailURL == nil)
    #expect(validated.collection.browseID == "MPREb_album")
    #expect(validated.collection.title == "Album")
    #expect(validated.collection.kind == .album)
    #expect(validated.collection.params == "params%3D%3D")
    #expect(validated.collection.subtitle == "Subtitle")
}

@Test func savedCollectionPolicyDeduplicatesAndAppliesIndependentLimits() {
    let first = makeSavedCollection(1, kind: .album, title: "First")
    let duplicate = makeSavedCollection(1, kind: .album, title: "Second")
    let withDuplicate = YouTubeMusicSavedCollectionPolicy.adding(
        duplicate,
        to: [first]
    )

    #expect(withDuplicate?.count == 1)
    #expect(withDuplicate?.first?.title == "First")

    let albums = (0..<55).map { makeSavedCollection($0, kind: .album) }
    let validated = YouTubeMusicSavedCollectionPolicy.validated(albums)
    #expect(validated.count == YouTubeMusicSavedCollectionPolicy.limitPerKind)
    #expect(validated.first?.browseID == "saved-0")
    #expect(validated.last?.browseID == "saved-49")
    #expect(YouTubeMusicSavedCollectionPolicy.adding(
        makeSavedCollection(100, kind: .album),
        to: validated
    ) == nil)

    let withOtherKinds = validated + [
        makeSavedCollection(100, kind: .playlist),
        makeSavedCollection(101, kind: .artist),
    ]
    #expect(YouTubeMusicSavedCollectionPolicy.count(of: .album, in: withOtherKinds) == 50)
    #expect(YouTubeMusicSavedCollectionPolicy.count(of: .playlist, in: withOtherKinds) == 1)
    #expect(YouTubeMusicSavedCollectionPolicy.count(of: .artist, in: withOtherKinds) == 1)
    #expect(YouTubeMusicSavedCollectionPolicy.adding(
        makeSavedCollection(102, kind: .station),
        to: withOtherKinds
    ) == nil)
    #expect(YouTubeMusicSavedCollectionPolicy.toggling(
        first,
        in: withOtherKinds
    )?.contains { $0.browseID == first.browseID } == false)
}

@Test func savedCollectionSnapshotRoundTripPreservesEverySupportedKind() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.savedCollections = [
        makeSavedCollection(1, kind: .album),
        makeSavedCollection(2, kind: .playlist),
        makeSavedCollection(3, kind: .artist),
    ]

    let validated = try snapshot.validated()
    let decoded = try JSONDecoder().decode(
        YouTubeLocalSnapshot.self,
        from: JSONEncoder().encode(validated)
    )

    #expect(decoded.schemaVersion == 9)
    #expect(decoded.savedCollections == validated.savedCollections)
    #expect(decoded.savedCollections.map(\.kind) == [.album, .playlist, .artist])
    #expect(try decoded.validated() == validated)
}

@Test func schemaEightMigrationAddsEmptySavedCollectionsAndPreservesSections() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 8
    original.subscriptions = [
        YouTubeLocalSubscription(
            channelID: makeLocalChannelID(1),
            title: "Channel",
            addedAt: 1
        ),
    ]
    original.savedCollections = [makeSavedCollection(1)]
    let data = try JSONEncoder().encode(original)
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object["savedCollections"] == nil)
    object["savedCollections"] = [["browseID": "unexpected"]]

    let migrated = try JSONDecoder().decode(
        YouTubeLocalSnapshot.self,
        from: JSONSerialization.data(withJSONObject: object)
    ).validated()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.savedCollections.isEmpty)
    #expect(migrated.subscriptions == original.subscriptions)
    #expect(migrated.settings == original.settings)
    #expect(migrated.musicQueue == original.musicQueue)
}
