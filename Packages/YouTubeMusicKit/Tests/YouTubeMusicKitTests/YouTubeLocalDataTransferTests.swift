import Foundation
import Testing
@testable import YouTubeMusicKit

@Test func transferRoundTripPreservesTheCompleteCurrentSnapshot() throws {
    let original = try makeLocalBackupSnapshot().validated()
    let data = try YouTubeLocalDataTransfer.encode(original)

    #expect(data.count <= YouTubeLocalDataTransfer.maximumBytes)
    #expect(try YouTubeLocalDataTransfer.decode(data) == original)
}

@Test func transferRejectsUnknownFieldsFutureSchemasAndOversizedFiles() throws {
    let original = try makeLocalBackupSnapshot().validated()
    let data = try YouTubeLocalDataTransfer.encode(original)
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["unexpected"] = true
    let unknownField = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: YouTubeLocalDataError.corruptTransfer) {
        try YouTubeLocalDataTransfer.decode(unknownField)
    }

    var nestedObject = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var settings = try #require(nestedObject["settings"] as? [String: Any])
    settings["unexpected"] = true
    nestedObject["settings"] = settings
    let nestedUnknownField = try JSONSerialization.data(withJSONObject: nestedObject)
    #expect(throws: YouTubeLocalDataError.corruptTransfer) {
        try YouTubeLocalDataTransfer.decode(nestedUnknownField)
    }

    object.removeValue(forKey: "unexpected")
    object["schemaVersion"] = YouTubeLocalSnapshot.currentSchemaVersion + 1
    let future = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: YouTubeLocalDataError.unsupportedSchemaVersion(10)) {
        try YouTubeLocalDataTransfer.decode(future)
    }

    let oversized = Data(repeating: 0, count: YouTubeLocalDataTransfer.maximumBytes + 1)
    #expect(throws: YouTubeLocalDataError.transferTooLarge(oversized.count)) {
        try YouTubeLocalDataTransfer.decode(oversized)
    }
}

@Test func invalidTransferDoesNotReplaceTheStoredSnapshot() async throws {
    let original = try makeLocalBackupSnapshot().validated()
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(original),
        migrationCompleted: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let before = storage.storedSnapshot()

    #expect(throws: YouTubeLocalDataError.corruptTransfer) {
        try YouTubeLocalDataTransfer.decode(Data("not-json".utf8))
    }
    var invalid = try makeLocalSnapshot().validated()
    invalid.settings.youtubeMaxRecents = 0
    await #expect(throws: YouTubeLocalDataError.invalidSettings) {
        try await repository.replace(with: invalid)
    }

    #expect(storage.storedSnapshot() == before)
    #expect(try await repository.snapshot() == original)
}

@Test func replacementPersistsTheImportedSnapshotAndRollsBackWriteFailures() async throws {
    let original = try makeLocalBackupSnapshot().validated()
    let imported = try makeLocalSnapshot().validated()
    let storage = MockLocalDataStorage(
        snapshot: try JSONEncoder().encode(original),
        migrationCompleted: true
    )
    let repository = YouTubeLocalDataRepository(storage: storage)
    _ = try await repository.snapshot()
    let before = storage.storedSnapshot()
    let failure = MockLocalDataFailure(message: "write failed")
    storage.setWriteError(failure)

    await #expect(throws: failure) {
        try await repository.replace(with: imported)
    }
    #expect(storage.storedSnapshot() == before)
    #expect(try await repository.snapshot() == original)

    storage.setWriteError(nil)
    let written = try await repository.replace(with: imported)
    #expect(written == imported)
    #expect(try await repository.snapshot() == imported)
    let encoded = try YouTubeLocalDataTransfer.encode(imported)
    #expect(storage.storedSnapshot() == encoded)
}
