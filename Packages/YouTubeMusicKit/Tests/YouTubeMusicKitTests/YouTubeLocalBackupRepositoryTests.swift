import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func backupRestoresLocalListsAfterRestartAndSnapshotPurge() async throws {
    let original = makeLocalBackupSnapshot()
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(original),
        migrationCompleted: true,
        isPurgeable: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    #expect(storage.storedLocalBackup() != nil)
    let restarted = try await YouTubeLocalDataRepository(storage: storage).snapshot()
    #expect(restarted.savedCollections == original.savedCollections)

    try storage.removeSnapshot(version: YouTubeLocalSnapshot.currentSchemaVersion)
    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()

    #expect(YouTubeLocalBackup(snapshot: restored) == YouTubeLocalBackup(snapshot: original))
    #expect(restored.subscriptions.count == 2)
    #expect(restored.musicPlaylists.count == 1)
    #expect(restored.musicPlaylists[0].songs.count == 2)
    #expect(restored.favorites.songs.count == 1)
    #expect(restored.watchLater.count == 1)
    #expect(restored.savedCollections.map(\.kind) == [.album, .playlist, .artist])
    #expect(restored.savedCollections.map(\.browseID) == ["saved-40", "saved-41", "saved-42"])
    #expect(restored.savedCollections.allSatisfy { $0.thumbnailURL == nil })
    #expect(restored.recents.isEmpty)
    #expect(storage.storedSnapshot() != nil)
}

@Test func deletedListsDoNotResurrectFromLegacyAfterPurge() async throws {
    let original = makeLocalBackupSnapshot()
    let legacy = YouTubeLegacyLocalData(
        recentVideoIDs: [makeLocalID(0).rawValue],
        favoritesJSON: try JSONEncoder().encode(original.favorites)
    )
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(original),
        legacy: legacy,
        migrationCompleted: true,
        isPurgeable: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    _ = try await repository.update { snapshot in
        snapshot.subscriptions = []
        snapshot.musicPlaylists = []
        snapshot.favorites = MusicFavorites()
        snapshot.watchLater = []
        snapshot.savedCollections = []
    }

    try storage.removeSnapshot(version: YouTubeLocalSnapshot.currentSchemaVersion)
    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()

    #expect(restored.subscriptions.isEmpty)
    #expect(restored.musicPlaylists.isEmpty)
    #expect(restored.favorites.isEmpty)
    #expect(restored.watchLater.isEmpty)
    #expect(restored.savedCollections.isEmpty)
}

@Test func backupWriteFailureRestoresPreviousSnapshotAndBackup() async throws {
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(makeLocalBackupSnapshot()),
        migrationCompleted: true,
        isPurgeable: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    let loaded = try await repository.snapshot()
    let originalSnapshot = storage.storedSnapshot()
    let originalBackup = storage.storedLocalBackup()
    let failure = MockLocalDataFailure(message: "defaults full")
    storage.setBackupWriteError(failure)

    await #expect(throws: failure) {
        try await repository.update { $0.recents = [] }
    }

    #expect(storage.storedSnapshot() == originalSnapshot)
    #expect(storage.storedLocalBackup() == originalBackup)
    #expect(try await repository.snapshot() == loaded)

    storage.setBackupWriteError(nil)
    let updated = try await repository.update { $0.recents = [] }
    #expect(updated.recents.isEmpty)
}

@Test func backupReadBackFailureRestoresPreviousSnapshotAndBackup() async throws {
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(makeLocalBackupSnapshot()),
        migrationCompleted: true,
        isPurgeable: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    let loaded = try await repository.snapshot()
    let originalSnapshot = storage.storedSnapshot()
    let originalBackup = storage.storedLocalBackup()
    let failure = MockLocalDataFailure(message: "defaults read failed")
    storage.setBackupReadErrorAfterNextWrite(failure)

    await #expect(throws: failure) {
        try await repository.update { $0.recents = [] }
    }

    #expect(storage.storedSnapshot() == originalSnapshot)
    #expect(storage.storedLocalBackup() == originalBackup)
    #expect(try await repository.snapshot() == loaded)
}

@Test func versionOneBackupMigratesWhenRestoringAfterPurge() async throws {
    let current = YouTubeLocalBackup(snapshot: makeLocalBackupSnapshot())
    let currentData = try YouTubeLocalBackupCompactor.encode(current)
    var object = try #require(
        JSONSerialization.jsonObject(with: currentData) as? [String: Any]
    )
    object["version"] = 1
    object.removeValue(forKey: "savedCollections")
    let versionOneData = try JSONSerialization.data(withJSONObject: object)
    let storage = MockLocalDataStorage(isPurgeable: true, backup: versionOneData)

    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()

    #expect(restored.schemaVersion == 9)
    #expect(restored.savedCollections.isEmpty)
    #expect(restored.subscriptions.count == 2)
    #expect(restored.musicPlaylists.count == 1)
    let writtenData = try #require(storage.storedLocalBackup())
    let written = try YouTubeLocalBackupCompactor.decode(writtenData)
    #expect(written.version == 2)
}

@Test func futureBackupIsRejectedWithoutReplacingSnapshotOrBackup() async throws {
    let futureData = try YouTubeLocalBackupCompactor.encode(YouTubeLocalBackup(version: 3))
    let storage = MockLocalDataStorage(
        isPurgeable: true,
        backup: futureData
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.unsupportedBackupVersion(3)) {
        try await repository.snapshot()
    }

    #expect(storage.storedSnapshot() == nil)
    #expect(storage.storedLocalBackup() == futureData)
}

@Test func corruptBackupIsRejectedWithoutWritingEmptySnapshot() async {
    let storage = MockLocalDataStorage(
        isPurgeable: true,
        backup: Data("not-json".utf8)
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.corruptLocalBackup) {
        try await repository.snapshot()
    }

    #expect(storage.storedSnapshot() == nil)
}
