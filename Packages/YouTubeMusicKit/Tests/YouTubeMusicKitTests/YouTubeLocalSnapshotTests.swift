import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func localSnapshotRoundTripPreservesAllowedData() throws {
    let original = try makeLocalSnapshot().validated()
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data)

    #expect(decoded == original)
    #expect(try decoded.validated() == original)
}

@Test func localSnapshotContainsOnlyExplicitSectionsAndSettings() throws {
    let data = try JSONEncoder().encode(makeLocalSnapshot())
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let settings = try #require(object["settings"] as? [String: Any])

    #expect(Set(object.keys) == Set(["schemaVersion", "settings", "recents", "progress", "favorites", "musicQueue"]))
    #expect(Set(settings.keys) == Set([
        "youtubeAutoplayNext", "youtubeMaxRecents", "youtubePreferredQualityItag",
        "youtubeLiveCaptions", "youtubeMusicAutoplayNext", "youtubeMusicLyrics",
        "youtubeMusicBackgroundAudio", "youtubeMusicMaxHistory",
    ]))

    let json = try #require(String(data: data, encoding: .utf8))
    for forbidden in ["httpHeaders", "requiredHttpHeaders", "visitorData", "accessToken", "cookie", "streamURL", "hlsURL", "subtitleURL"] {
        #expect(!json.contains(forbidden))
    }
}

@Test func localSnapshotValidationPreservesOrderAndAppliesLimits() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.settings.youtubeMaxRecents = 2
    snapshot.settings.youtubeMusicMaxHistory = 2
    snapshot.recents = [makeLocalID(0), makeLocalID(0), makeLocalID(1), makeLocalID(2)]
    snapshot.musicQueue.history = [makeLocalSong(0), makeLocalSong(1), makeLocalSong(2)]
    snapshot.musicQueue.upNext = (0..<1_005).map { makeLocalSong($0) }
    snapshot.progress = Dictionary(uniqueKeysWithValues: (0..<55).map { index in
        (makeLocalID(index).rawValue, makeLocalProgress(index, updatedAt: TimeInterval(index)))
    })

    let validated = try snapshot.validated()

    #expect(validated.recents == [makeLocalID(0), makeLocalID(1)])
    #expect(validated.musicQueue.history.map(\.videoID) == [makeLocalID(0), makeLocalID(1)])
    #expect(validated.musicQueue.upNext.count == YouTubeLocalSnapshot.maximumPersistedQueueCount)
    #expect(validated.progress.count == YouTubeLocalSnapshot.progressLimit)
    #expect(validated.progress[makeLocalID(0).rawValue] == nil)
    #expect(validated.progress[makeLocalID(54).rawValue] != nil)
}

@Test func localSnapshotValidationDropsInvalidResumePositions() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.progress = [
        makeLocalID(0).rawValue: YouTubeProgress(positionMs: 4_999, durationMs: 120_000, updatedAt: 1),
        makeLocalID(1).rawValue: YouTubeProgress(positionMs: 114_000, durationMs: 120_000, updatedAt: 2),
        makeLocalID(2).rawValue: YouTubeProgress(positionMs: .infinity, durationMs: 120_000, updatedAt: 3),
        makeLocalID(3).rawValue: YouTubeProgress(positionMs: 30_000, durationMs: 120_000, updatedAt: .nan),
        "invalid": makeLocalProgress(4, updatedAt: 5),
    ]

    #expect(try snapshot.validated().progress.isEmpty)
}

@Test func localSnapshotRejectsFutureSchemaAndInvalidSettings() {
    var future = makeLocalSnapshot()
    future.schemaVersion += 1
    var invalid = makeLocalSnapshot()
    invalid.settings.youtubeMaxRecents = 0

    #expect(throws: YouTubeLocalDataError.unsupportedSchemaVersion(2)) { try future.validated() }
    #expect(throws: YouTubeLocalDataError.invalidSettings) { try invalid.validated() }
}
