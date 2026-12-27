import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func legacyMigrationPreservesOrderDeduplicatesAndIsIdempotent() async throws {
    let firstSong = makeLocalSong(8, title: "Existing metadata")
    let duplicateSong = makeLocalSong(8, title: "Duplicate metadata")
    let settings = YouTubeLocalSettings(youtubeMaxRecents: 2, youtubeMusicMaxHistory: 2)
    let legacy = YouTubeLegacyLocalData(
        recentVideoIDs: [makeLocalID(0).rawValue, makeLocalID(0).rawValue, "invalid", makeLocalID(1).rawValue, makeLocalID(2).rawValue],
        progressJSON: try JSONEncoder().encode([makeLocalID(3).rawValue: makeLocalProgress(3, updatedAt: 30)]),
        favoritesJSON: try JSONEncoder().encode(MusicFavorites(songs: [firstSong, duplicateSong, makeLocalSong(9)])),
        settings: settings
    )
    let storage = MockLocalDataStorage(legacy: legacy)
    let repository = YouTubeLocalDataRepository(storage: storage)

    let first = try await repository.snapshot()
    let secondLaunch = YouTubeLocalDataRepository(storage: storage)
    let second = try await secondLaunch.snapshot()

    #expect(first.recents == [makeLocalID(0), makeLocalID(1)])
    #expect(first.favorites.songs.map(\.title) == ["Existing metadata", "Song 9"])
    #expect(first.progress[makeLocalID(3).rawValue]?.updatedAt == 30)
    #expect(first.musicQueue.isEmpty)
    #expect(second == first)
    #expect(storage.writeCount() == 1)
    #expect(storage.migrationCompleted())
}

@Test func corruptLegacyDataDoesNotWriteOrMarkMigrationAndCanBeRetried() async throws {
    let legacy = YouTubeLegacyLocalData(progressJSON: Data("not-json".utf8))
    let storage = MockLocalDataStorage(legacy: legacy)
    let repository = YouTubeLocalDataRepository(storage: storage)

    do {
        _ = try await repository.snapshot()
        Issue.record("Expected corrupt legacy progress to fail")
    } catch {
        #expect(error as? YouTubeLocalDataError == .corruptLegacyProgress)
    }
    #expect(storage.storedSnapshot() == nil)
    #expect(!storage.migrationCompleted())

    storage.setLegacy(.success(YouTubeLegacyLocalData(recentVideoIDs: [makeLocalID(0).rawValue])))
    let retried = try await repository.snapshot()
    #expect(retried.recents == [makeLocalID(0)])
    #expect(storage.migrationCompleted())
}

@Test func corruptLegacyFavoritesDoNotWriteOrMarkMigration() async throws {
    let storage = MockLocalDataStorage(
        legacy: YouTubeLegacyLocalData(favoritesJSON: Data("not-json".utf8))
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.corruptLegacyFavorites) {
        try await repository.snapshot()
    }
    #expect(storage.storedSnapshot() == nil)
    #expect(!storage.migrationCompleted())
    #expect(try storage.readLegacy().favoritesJSON == Data("not-json".utf8))
}

@Test func legacyMigrationAppliesResumePolicyAndProgressLimit() async throws {
    var entries = Dictionary(uniqueKeysWithValues: (0..<55).map { index in
        (makeLocalID(index).rawValue, makeLocalProgress(index, updatedAt: TimeInterval(index)))
    })
    entries[makeLocalID(100).rawValue] = YouTubeProgress(
        positionMs: 4_999,
        durationMs: 120_000,
        updatedAt: 100
    )
    entries[makeLocalID(101).rawValue] = YouTubeProgress(
        positionMs: 114_000,
        durationMs: 120_000,
        updatedAt: 101
    )
    let storage = MockLocalDataStorage(
        legacy: YouTubeLegacyLocalData(progressJSON: try JSONEncoder().encode(entries))
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let migrated = try await repository.snapshot()

    #expect(migrated.progress.count == YouTubeLocalSnapshot.progressLimit)
    #expect(migrated.progress[makeLocalID(0).rawValue] == nil)
    #expect(migrated.progress[makeLocalID(54).rawValue] != nil)
    #expect(migrated.progress[makeLocalID(100).rawValue] == nil)
    #expect(migrated.progress[makeLocalID(101).rawValue] == nil)
}

@Test func corruptExistingSnapshotIsNeverOverwrittenByLegacyData() async throws {
    let corrupt = Data("corrupt".utf8)
    let storage = MockLocalDataStorage(
        snapshot: corrupt,
        legacy: YouTubeLegacyLocalData(recentVideoIDs: [makeLocalID(0).rawValue])
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.corruptSnapshot) {
        try await repository.snapshot()
    }
    #expect(storage.storedSnapshot() == corrupt)
    #expect(storage.writeCount() == 0)
    #expect(!storage.migrationCompleted())
}

@Test func writeFailureLeavesPreviousSnapshotIntegralAndRetrySucceeds() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    let original = try await repository.snapshot()
    let originalData = storage.storedSnapshot()
    storage.setWriteError(MockLocalDataFailure(message: "disk full"))

    do {
        _ = try await repository.update { $0.remember(recent: makeLocalID(0)) }
        Issue.record("Expected write to fail")
    } catch {
        #expect(error is MockLocalDataFailure)
    }
    #expect(storage.storedSnapshot() == originalData)
    #expect(try await repository.snapshot() == original)

    storage.setWriteError(nil)
    let updated = try await repository.update { $0.remember(recent: makeLocalID(0)) }
    #expect(updated.recents == [makeLocalID(0)])
    #expect(storage.storedSnapshot() != originalData)
}

@Test func migrationMarkerIsWrittenOnlyAfterValidatedFileAndRetried() async throws {
    let storage = MockLocalDataStorage()
    storage.setMarkerError(MockLocalDataFailure(message: "defaults unavailable"))
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: MockLocalDataFailure(message: "defaults unavailable")) {
        try await repository.snapshot()
    }
    #expect(storage.storedSnapshot() != nil)
    #expect(!storage.migrationCompleted())
    #expect(storage.writeCount() == 1)

    storage.setMarkerError(nil)
    _ = try await repository.snapshot()
    #expect(storage.migrationCompleted())
    #expect(storage.writeCount() == 1)
}

@Test func missingFileAfterMigrationDoesNotSilentlyRemigrateStaleLegacyKeys() async {
    let storage = MockLocalDataStorage(
        legacy: YouTubeLegacyLocalData(recentVideoIDs: [makeLocalID(0).rawValue]),
        migrationCompleted: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.snapshotMissing) {
        try await repository.snapshot()
    }
    #expect(storage.writeCount() == 0)
}

@Test func purgeableStorageRecreatesSnapshotAfterCachePurge() async throws {
    let storage = MockLocalDataStorage(
        legacy: YouTubeLegacyLocalData(recentVideoIDs: [makeLocalID(0).rawValue]),
        migrationCompleted: true,
        isPurgeable: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let snapshot = try await repository.snapshot()

    #expect(snapshot.recents == [makeLocalID(0)])
    #expect(storage.writeCount() == 1)
    #expect(storage.migrationCompleted())
}

@Test func reducingSettingsTrimsRecentsProgressAndQueueHistoryAtomically() async throws {
    var legacySnapshot = makeLocalSnapshot()
    legacySnapshot.recents = (0..<10).map { makeLocalID($0) }
    legacySnapshot.musicQueue.history = (0..<10).map { makeLocalSong($0) }
    legacySnapshot.progress = Dictionary(uniqueKeysWithValues: (0..<55).map { index in
        (makeLocalID(index).rawValue, makeLocalProgress(index, updatedAt: TimeInterval(index)))
    })
    let storage = MockLocalDataStorage(snapshot: try JSONEncoder().encode(legacySnapshot), migrationCompleted: true)
    let repository = YouTubeLocalDataRepository(storage: storage)

    let updated = try await repository.update { snapshot in
        var settings = snapshot.settings
        settings.youtubeMaxRecents = 3
        settings.youtubeMusicMaxHistory = 2
        snapshot.apply(settings: settings)
    }

    #expect(updated.recents == [makeLocalID(0), makeLocalID(1), makeLocalID(2)])
    #expect(updated.musicQueue.history.map(\.videoID) == [makeLocalID(0), makeLocalID(1)])
    #expect(updated.progress.count == YouTubeLocalSnapshot.progressLimit)
    #expect(updated.progress[makeLocalID(0).rawValue] == nil)
}

@Test func oversizedSnapshotIsRejectedBeforeAnyWrite() async {
    let data = Data(repeating: 0, count: YouTubeLocalSnapshot.maximumSnapshotBytes + 1)
    let storage = MockLocalDataStorage(snapshot: data, migrationCompleted: true)
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.snapshotTooLarge(data.count)) {
        try await repository.snapshot()
    }
    #expect(storage.storedSnapshot() == data)
    #expect(storage.writeCount() == 0)
}

@Test func actorSerializesConcurrentUpdatesWithoutLostWrites() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.update { snapshot in
        snapshot.apply(settings: YouTubeLocalSettings(youtubeMaxRecents: 100))
    }

    await withTaskGroup(of: Void.self) { group in
        for index in 0..<20 {
            group.addTask {
                _ = try? await repository.update { snapshot in
                    snapshot.remember(recent: makeLocalID(index))
                }
            }
        }
    }

    let snapshot = try await repository.snapshot()
    #expect(snapshot.recents.count == 20)
    #expect(Set(snapshot.recents) == Set((0..<20).map(makeLocalID)))
    #expect(storage.writeCount() == 22)
}

@Test func futureSnapshotVersionIsRejectedWithoutAnyWrite() async throws {
    var future = makeLocalSnapshot()
    future.schemaVersion = 10
    let futureData = try JSONEncoder().encode(future)
    let storage = MockLocalDataStorage(snapshot: futureData, migrationCompleted: true, version: 10)
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.unsupportedSchemaVersion(10)) {
        try await repository.snapshot()
    }

    #expect(storage.storedSnapshot(version: 10) == futureData)
    #expect(storage.storedSnapshot(version: 9) == nil)
    #expect(storage.writeCount() == 0)
}

@Test func schemaSevenFileMigratesToCurrentAndPersistsContentFiltersAfterRelaunch() async throws {
    var versionSeven = makeLocalSnapshot()
    versionSeven.schemaVersion = 7
    let versionSevenData = try JSONEncoder().encode(versionSeven)
    let storage = MockLocalDataStorage(
        snapshot: versionSevenData,
        migrationCompleted: true,
        version: 7
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let migrated = try await repository.snapshot()
    #expect(migrated.schemaVersion == 9)
    #expect(migrated.contentFilters == .empty)
    #expect(storage.storedSnapshot(version: 7) == versionSevenData)
    #expect(storage.storedSnapshot(version: 9) != nil)

    _ = try await repository.update { snapshot in
        snapshot.contentFilters = YouTubeLocalContentFilterPolicy.hiding(
            video: makeLocalMetadata(1, isShort: true),
            at: 1,
            in: snapshot.contentFilters
        ).filters
        snapshot.contentFilters.hidesShorts = true
    }

    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()
    #expect(restored.contentFilters.hidesShorts)
    #expect(restored.contentFilters.hiddenVideos.first?.metadata.isShort == true)
    #expect(storage.storedSnapshot(version: 7) == versionSevenData)
    #expect(try await YouTubeLocalDataRepository(storage: storage).snapshot() == restored)
}

@Test func schemaEightFileMigratesToNineAndRemainsAvailableForRollback() async throws {
    var versionEight = makeLocalSnapshot()
    versionEight.schemaVersion = 8
    let versionEightData = try JSONEncoder().encode(versionEight)
    let storage = MockLocalDataStorage(
        snapshot: versionEightData,
        migrationCompleted: true,
        version: 8
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let migrated = try await repository.snapshot()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.savedCollections.isEmpty)
    #expect(storage.storedSnapshot(version: 8) == versionEightData)
    #expect(storage.storedSnapshot(version: 9) != nil)
    #expect(storage.migrationCompleted(version: 8))
    #expect(storage.migrationCompleted(version: 9))
    #expect(storage.writeCount() == 1)

    let secondLaunch = YouTubeLocalDataRepository(storage: storage)
    #expect(try await secondLaunch.snapshot() == migrated)
    #expect(storage.writeCount() == 1)
}

@Test func schemaOneFileMigratesToCurrentVersionAndRemainsAvailableForRollback() async throws {
    var versionOne = makeLocalSnapshot()
    versionOne.schemaVersion = 1
    let versionOneData = try JSONEncoder().encode(versionOne)
    let storage = MockLocalDataStorage(
        snapshot: versionOneData,
        migrationCompleted: true,
        version: 1
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let migrated = try await repository.snapshot()

    #expect(migrated.schemaVersion == 9)
    #expect(storage.storedSnapshot(version: 1) == versionOneData)
    #expect(storage.storedSnapshot(version: 9) != nil)
    #expect(storage.migrationCompleted(version: 1))
    #expect(storage.migrationCompleted(version: 9))
    #expect(storage.writeCount() == 1)

    let secondLaunch = YouTubeLocalDataRepository(storage: storage)
    #expect(try await secondLaunch.snapshot() == migrated)
    #expect(storage.writeCount() == 1)
}

@Test func schemaThreeFileMigratesToCurrentAndPreservesQueueOccurrences() async throws {
    var versionThree = makeLocalSnapshot()
    versionThree.schemaVersion = 3
    versionThree.musicQueue.upNext = [
        makeLocalSong(8, title: "First", queueEntryID: "first"),
        makeLocalSong(8, title: "Second", queueEntryID: "second"),
    ]
    let versionThreeData = try JSONEncoder().encode(versionThree)
    let storage = MockLocalDataStorage(
        snapshot: versionThreeData,
        migrationCompleted: true,
        version: 3
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let migrated = try await repository.snapshot()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.musicQueue.upNext.map(\.queueEntryID) == ["first", "second"])
    #expect(migrated.musicQueue.upNext.map(\.videoID) == [makeLocalID(8), makeLocalID(8)])
    #expect(storage.storedSnapshot(version: 3) == versionThreeData)
    #expect(storage.storedSnapshot(version: 9) != nil)
    #expect(storage.migrationCompleted(version: 9))
    #expect(try await YouTubeLocalDataRepository(storage: storage).snapshot() == migrated)
}

@Test func readBackFailureRestoresPreviousCurrentSnapshot() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    let original = try await repository.snapshot()
    let originalData = storage.storedSnapshot(version: 9)
    let failure = MockLocalDataFailure(message: "read back failed")
    storage.setReadErrorAfterNextWrite(failure)

    await #expect(throws: failure) {
        try await repository.update { $0.remember(search: "new query") }
    }

    #expect(storage.storedSnapshot(version: 9) == originalData)
    #expect(try await repository.snapshot() == original)
    #expect(storage.migrationCompleted(version: 9))
}

@Test func failedSchemaMigrationKeepsVersionOneAndRemovesPartialCurrentVersion() async throws {
    var versionOne = makeLocalSnapshot()
    versionOne.schemaVersion = 1
    let versionOneData = try JSONEncoder().encode(versionOne)
    let storage = MockLocalDataStorage(
        snapshot: versionOneData,
        migrationCompleted: true,
        version: 1
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    let failure = MockLocalDataFailure(message: "read back failed")
    storage.setReadErrorAfterNextWrite(failure)

    await #expect(throws: failure) {
        try await repository.snapshot()
    }

    #expect(storage.storedSnapshot(version: 1) == versionOneData)
    #expect(storage.storedSnapshot(version: 9) == nil)
    #expect(!storage.migrationCompleted(version: 9))

    let migrated = try await repository.snapshot()
    #expect(migrated.schemaVersion == 9)
    #expect(storage.storedSnapshot(version: 1) == versionOneData)
    #expect(storage.migrationCompleted(version: 9))
}

@Test func schemaTwoFileMigratesToCurrentVersionIdempotentlyAndPreservesRollbackSnapshot() async throws {
    var versionTwo = makeLocalSnapshot()
    versionTwo.schemaVersion = 2
    versionTwo.playbackPreferences.playbackRate = 1.75
    let encodedVersionTwo = try JSONEncoder().encode(versionTwo)
    var versionTwoObject = try #require(
        JSONSerialization.jsonObject(with: encodedVersionTwo) as? [String: Any]
    )
    versionTwoObject["playbackPreferences"] = [
        "playbackRate": 1.75,
        "hasExplicitSubtitlePreference": false,
        "subtitlesEnabled": false,
    ]
    let versionTwoData = try JSONSerialization.data(withJSONObject: versionTwoObject)
    let storage = MockLocalDataStorage(
        snapshot: versionTwoData,
        migrationCompleted: true,
        version: 2
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    let migrated = try await repository.snapshot()

    #expect(migrated.schemaVersion == 9)
    #expect(migrated.playbackPreferences.playbackRate == 1)
    #expect(migrated.recents == versionTwo.recents)
    #expect(migrated.progress == versionTwo.progress)
    #expect(migrated.favorites == versionTwo.favorites)
    #expect(migrated.musicQueue == versionTwo.musicQueue)
    #expect(migrated.subscriptions == versionTwo.subscriptions)
    #expect(migrated.history == versionTwo.history)
    #expect(migrated.watchLater == versionTwo.watchLater)
    #expect(migrated.searchHistory == versionTwo.searchHistory)
    #expect(storage.storedSnapshot(version: 2) == versionTwoData)
    #expect(storage.storedSnapshot(version: 9) != nil)
    #expect(storage.migrationCompleted(version: 2))
    #expect(storage.migrationCompleted(version: 9))
    #expect(storage.writeCount() == 1)

    let secondLaunch = YouTubeLocalDataRepository(storage: storage)
    #expect(try await secondLaunch.snapshot() == migrated)
    #expect(storage.writeCount() == 1)
}

@Test func failedSchemaTwoMigrationKeepsVersionTwoAndRemovesPartialCurrent() async throws {
    var versionTwo = makeLocalSnapshot()
    versionTwo.schemaVersion = 2
    let versionTwoData = try JSONEncoder().encode(versionTwo)
    let storage = MockLocalDataStorage(
        snapshot: versionTwoData,
        migrationCompleted: true,
        version: 2
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    let failure = MockLocalDataFailure(message: "read back failed")
    storage.setReadErrorAfterNextWrite(failure)

    await #expect(throws: failure) {
        try await repository.snapshot()
    }

    #expect(storage.storedSnapshot(version: 2) == versionTwoData)
    #expect(storage.storedSnapshot(version: 9) == nil)
    #expect(!storage.migrationCompleted(version: 9))

    let migrated = try await repository.snapshot()
    #expect(migrated.schemaVersion == 9)
    #expect(storage.storedSnapshot(version: 2) == versionTwoData)
    #expect(storage.migrationCompleted(version: 9))
}

@Test func missingVersionTwoFileWithMarkerDoesNotRemigrateLegacyKeys() async throws {
    let storage = MockLocalDataStorage(
        legacy: YouTubeLegacyLocalData(recentVideoIDs: [makeLocalID(0).rawValue]),
        migrationCompleted: true,
        version: 2
    )
    let repository = YouTubeLocalDataRepository(storage: storage)

    await #expect(throws: YouTubeLocalDataError.snapshotMissing) {
        try await repository.snapshot()
    }
    #expect(storage.writeCount() == 0)
}
