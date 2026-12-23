import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func checkpointRoundTripAppliesNewestProgressToSnapshotAndHistory() throws {
    let videoID = makeLocalID(1)
    let old = YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: 10)
    let new = YouTubeProgress(positionMs: 60_000, durationMs: 120_000, updatedAt: 20)
    var snapshot = makeLocalSnapshot()
    snapshot.progress = [videoID.rawValue: old]
    snapshot.history = [YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1),
        firstPlayedAt: 1,
        lastPlayedAt: 1,
        progress: old
    )]
    let checkpoint = YouTubeLocalProgressCheckpoint(progress: [videoID.rawValue: new])
    let decoded = try JSONDecoder().decode(
        YouTubeLocalProgressCheckpoint.self,
        from: JSONEncoder().encode(checkpoint)
    )

    let merged = decoded.applying(to: snapshot)

    #expect(merged.progress[videoID.rawValue] == new)
    #expect(merged.history.first { $0.videoID == videoID }?.progress == new)

    let stale = YouTubeLocalProgressCheckpoint(progress: [videoID.rawValue: old])
    let newerSnapshot = checkpoint.applying(to: snapshot)
    #expect(stale.applying(to: newerSnapshot).progress[videoID.rawValue] == new)
}

@Test func checkpointValidationBoundsEntriesAndDropsInvalidProgress() throws {
    var entries = Dictionary(uniqueKeysWithValues: (0..<55).map { index in
        (makeLocalID(index).rawValue, makeLocalProgress(index, updatedAt: TimeInterval(index)))
    })
    entries["invalid"] = makeLocalProgress(100, updatedAt: 100)
    entries[makeLocalID(100).rawValue] = YouTubeProgress(
        positionMs: 4_999,
        durationMs: 120_000,
        updatedAt: 100
    )

    let validated = YouTubeLocalProgressCheckpoint(progress: entries).validated()

    #expect(validated.progress.count == YouTubeLocalSnapshot.progressLimit)
    #expect(validated.progress[makeLocalID(0).rawValue] == nil)
    #expect(validated.progress[makeLocalID(54).rawValue] != nil)
    #expect(validated.progress["invalid"] == nil)
    #expect(validated.progress[makeLocalID(100).rawValue] == nil)
    #expect(try JSONEncoder().encode(validated).count <= YouTubeLocalProgressCheckpoint.maximumBytes)
}

@Test func checkpointWritesDoNotRewriteSnapshotAndSurviveRelaunch() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let snapshotWrites = storage.writeCount()
    let videoID = makeLocalID(1)
    let progress = YouTubeProgress(positionMs: 45_000, durationMs: 120_000, updatedAt: 20)

    let updated = try await repository.updateProgressCheckpoint([videoID.rawValue: progress])

    #expect(updated.progress[videoID.rawValue] == progress)
    #expect(storage.writeCount() == snapshotWrites)
    #expect(storage.progressCheckpointWriteCount() == 1)
    #expect(storage.storedProgressCheckpoint() != nil)

    let relaunched = YouTubeLocalDataRepository(storage: storage)
    let restored = try await relaunched.snapshot()
    #expect(restored.progress[videoID.rawValue] == progress)
    #expect(storage.writeCount() == snapshotWrites)
}

@Test func staleCheckpointEntryDoesNotRegressNewerProgress() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let videoID = makeLocalID(1)
    let newest = YouTubeProgress(positionMs: 60_000, durationMs: 120_000, updatedAt: 20)
    let stale = YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: 10)
    _ = try await repository.updateProgressCheckpoint([videoID.rawValue: newest])

    let updated = try await repository.updateProgressCheckpoint([videoID.rawValue: stale])

    #expect(updated.progress[videoID.rawValue] == newest)
}

@Test func completedProgressConsolidatesAndClearsSnapshotAndHistory() async throws {
    let videoID = makeLocalID(1)
    let old = YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: 10)
    var initial = makeLocalSnapshot()
    initial.progress = [videoID.rawValue: old]
    initial.history = [YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1),
        firstPlayedAt: 1,
        lastPlayedAt: 1,
        progress: old
    )]
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(initial),
        migrationCompleted: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let completed = YouTubeProgress(positionMs: 120_000, durationMs: 120_000, updatedAt: 20)

    let updated = try await repository.updateProgressCheckpoint([videoID.rawValue: completed])

    #expect(updated.progress[videoID.rawValue] == nil)
    #expect(updated.history.first { $0.videoID == videoID }?.progress == nil)
    #expect(storage.storedProgressCheckpoint() == nil)
}

@Test func fullSnapshotUpdateConsolidatesAndRemovesCheckpoint() async throws {
    let storage = MockLocalDataStorage()
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let videoID = makeLocalID(1)
    let progress = YouTubeProgress(positionMs: 45_000, durationMs: 120_000, updatedAt: 20)
    _ = try await repository.updateProgressCheckpoint([videoID.rawValue: progress])
    let snapshotWrites = storage.writeCount()

    _ = try await repository.update { $0.remember(search: "daft punk") }

    #expect(storage.writeCount() == snapshotWrites + 1)
    #expect(storage.storedProgressCheckpoint() == nil)
    let restored = try await YouTubeLocalDataRepository(storage: storage).snapshot()
    #expect(restored.progress[videoID.rawValue] == progress)
    #expect(restored.searchHistory == ["daft punk"])
}
