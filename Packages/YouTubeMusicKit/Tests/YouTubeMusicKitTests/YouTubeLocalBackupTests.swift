import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func backupRoundTripPreservesLocalListsAndPlaylistOccurrences() throws {
    let backup = YouTubeLocalBackup(snapshot: makeLocalBackupSnapshot())
    let encoded = try YouTubeLocalBackupCompactor.encoded(backup)

    #expect(encoded.data.count <= YouTubeLocalBackup.maximumBytes)
    #expect(encoded.backup == backup)

    let decoded = try YouTubeLocalBackupCompactor.decode(encoded.data)
    let restored = try decoded.applying(to: YouTubeLocalSnapshot()).validated()

    #expect(decoded == backup)
    #expect(YouTubeLocalBackup(snapshot: restored) == backup)
    #expect(restored.musicPlaylists.first?.songs.map(\.videoID) == [makeLocalID(10), makeLocalID(10)])
    #expect(restored.musicPlaylists.first?.songs.map(\.queueEntryID) == [
        "backup-occurrence-1",
        "backup-occurrence-2",
    ])
    #expect(restored.favorites.songs.first?.artists.isEmpty == true)
    #expect(restored.subscriptions.first?.thumbnailURL == nil)
    #expect(restored.watchLater.first?.metadata.origin == .music)
    #expect(restored.savedCollections.map(\.kind) == [.album, .playlist, .artist])
    #expect(restored.savedCollections.allSatisfy { $0.thumbnailURL == nil })
}

@Test func backupCompactionKeepsHigherPriorityListsWithinByteLimit() throws {
    let backup = YouTubeLocalBackup(snapshot: makeLocalBackupSnapshot())
    var expected = backup
    expected.playlists = []
    expected.favorites = []
    expected.watchLater = []
    let maximumBytes = try YouTubeLocalBackupCompactor.encode(expected).count
    let fullData = try YouTubeLocalBackupCompactor.encode(backup)
    #expect(fullData.count > maximumBytes)

    let compacted = try YouTubeLocalBackupCompactor.encoded(
        backup,
        maximumBytes: maximumBytes
    )

    #expect(compacted.data.count <= maximumBytes)
    #expect(compacted.backup == expected)
    #expect(compacted.backup.subscriptions == backup.subscriptions)
    #expect(compacted.backup.playlists.isEmpty)
    #expect(compacted.backup.favorites.isEmpty)
    #expect(compacted.backup.watchLater.isEmpty)
}

@Test func backupCompactionRespectsDefault200KiBLimit() throws {
    var snapshot = YouTubeLocalSnapshot()
    snapshot.subscriptions = (0..<YouTubeLocalSubscriptionPolicy.limit).map { index in
        YouTubeLocalSubscription(
            channelID: makeLocalChannelID(index),
            title: String(repeating: "S", count: YouTubeLocalVideoMetadata.maximumTextLength),
            addedAt: TimeInterval(index)
        )
    }
    let backup = YouTubeLocalBackup(snapshot: snapshot)
    let fullData = try YouTubeLocalBackupCompactor.encode(backup)
    #expect(fullData.count > YouTubeLocalBackup.maximumBytes)

    let compacted = try YouTubeLocalBackupCompactor.encoded(backup)

    #expect(compacted.data.count <= YouTubeLocalBackup.maximumBytes)
    #expect(!compacted.backup.subscriptions.isEmpty)
    #expect(compacted.backup.subscriptions.count < backup.subscriptions.count)
    #expect(try YouTubeLocalBackupCompactor.decode(compacted.data) == compacted.backup)
}

@Test func backupVersionOneMigratesToVersionTwoAndDropsFutureFields() throws {
    let current = YouTubeLocalBackup(snapshot: makeLocalBackupSnapshot())
    let currentData = try YouTubeLocalBackupCompactor.encode(current)
    var object = try #require(
        JSONSerialization.jsonObject(with: currentData) as? [String: Any]
    )
    object["version"] = 1
    object["savedCollections"] = [["browseID": "unexpected"]]

    let migrated = try YouTubeLocalBackupCompactor.decode(
        JSONSerialization.data(withJSONObject: object)
    )
    #expect(migrated.version == 2)
    #expect(migrated.savedCollections.isEmpty)
    #expect(migrated.subscriptions == current.subscriptions)
    #expect(migrated.playlists == current.playlists)
    #expect(migrated.favorites == current.favorites)
    #expect(migrated.watchLater == current.watchLater)

    object.removeValue(forKey: "savedCollections")
    let withoutFutureField = try YouTubeLocalBackupCompactor.decode(
        JSONSerialization.data(withJSONObject: object)
    )
    #expect(withoutFutureField.version == 2)
    #expect(withoutFutureField.savedCollections.isEmpty)
}

@Test func backupCompactionKeepsSavedCollectionsBeforeOtherLists() throws {
    let backup = YouTubeLocalBackup(snapshot: makeLocalBackupSnapshot())
    var expected = backup
    expected.subscriptions = []
    expected.playlists = []
    expected.favorites = []
    expected.watchLater = []
    let maximumBytes = try YouTubeLocalBackupCompactor.encode(expected).count

    let compacted = try YouTubeLocalBackupCompactor.encoded(
        backup,
        maximumBytes: maximumBytes
    )

    #expect(compacted.data.count <= maximumBytes)
    #expect(compacted.backup == expected)
    #expect(compacted.backup.savedCollections == backup.savedCollections)
    #expect(compacted.backup.subscriptions.isEmpty)
}

@Test func backupDecodeRejectsCorruptFutureAndOversizedData() throws {
    let futureData = try YouTubeLocalBackupCompactor.encode(YouTubeLocalBackup(version: 3))
    #expect(throws: YouTubeLocalDataError.unsupportedBackupVersion(3)) {
        try YouTubeLocalBackupCompactor.decode(futureData)
    }
    #expect(throws: YouTubeLocalDataError.corruptLocalBackup) {
        try YouTubeLocalBackupCompactor.decode(Data("not-json".utf8))
    }

    let oversized = Data(repeating: 0, count: YouTubeLocalBackup.maximumBytes + 1)
    #expect(throws: YouTubeLocalDataError.localBackupTooLarge(oversized.count)) {
        try YouTubeLocalBackupCompactor.decode(oversized)
    }
}

@Test func backupValidationRejectsDuplicateSavedCollectionIDs() {
    var backup = YouTubeLocalBackup(snapshot: makeLocalBackupSnapshot())
    let duplicate = backup.savedCollections[0]
    backup.savedCollections.append(duplicate)

    #expect(throws: YouTubeLocalDataError.corruptLocalBackup) {
        try backup.validated()
    }
}

@Test func backupValidationRejectsDuplicatePlaylistOccurrenceIDs() {
    var snapshot = makeLocalBackupSnapshot()
    snapshot.musicPlaylists[0].songs[1] = makeLocalSong(
        11,
        title: "Duplicate occurrence ID",
        queueEntryID: "backup-occurrence-1"
    )
    let backup = YouTubeLocalBackup(snapshot: snapshot)

    #expect(throws: YouTubeLocalDataError.corruptLocalBackup) {
        try backup.validated()
    }
}
