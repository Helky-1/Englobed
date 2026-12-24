import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func subscriptionsDeduplicatePreserveOrderAndApplyLimit() {
    let first = YouTubeLocalSubscription(channelID: makeLocalChannelID(1), title: "Original", addedAt: 1)
    let duplicate = YouTubeLocalSubscription(channelID: makeLocalChannelID(1), title: "Duplicate", addedAt: 2)
    let second = YouTubeLocalSubscription(channelID: makeLocalChannelID(2), title: "Second", addedAt: 3)

    let validated = YouTubeLocalSubscriptionPolicy.validated([first, duplicate, second])
    #expect(validated.map(\.channelID) == [makeLocalChannelID(1), makeLocalChannelID(2)])
    #expect(validated.first?.title == "Original")

    let full = (0..<500).map {
        YouTubeLocalSubscription(channelID: makeLocalChannelID($0), title: "Channel \($0)", addedAt: TimeInterval($0))
    }
    let extra = YouTubeLocalSubscription(channelID: makeLocalChannelID(500), title: "Extra", addedAt: 500)
    let rejected = YouTubeLocalSubscriptionPolicy.adding(extra, to: full)
    #expect(!rejected.added)
    #expect(rejected.entries.count == 500)

    let removed = YouTubeLocalSubscriptionPolicy.removing(makeLocalChannelID(0), from: full)
    let added = YouTubeLocalSubscriptionPolicy.adding(extra, to: removed)
    #expect(added.added)
    #expect(added.entries.count == 500)
    #expect(added.entries.last?.channelID == makeLocalChannelID(500))
}

@Test func historyConflictUsesNewestDateAndExistingWinsEquality() {
    let existing = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1, title: "Existing"),
        firstPlayedAt: 1,
        lastPlayedAt: 10
    )
    let equal = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1, title: "Equal"),
        firstPlayedAt: 2,
        lastPlayedAt: 10
    )
    let newer = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1, title: "Newer"),
        firstPlayedAt: 2,
        lastPlayedAt: 20
    )
    let older = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1, title: "Older"),
        firstPlayedAt: 1,
        lastPlayedAt: 5
    )

    #expect(YouTubeLocalHistoryPolicy.merging([equal], into: [existing]).first?.metadata.title == "Existing")
    #expect(YouTubeLocalHistoryPolicy.merging([newer], into: [existing]).first?.metadata.title == "Newer")
    #expect(YouTubeLocalHistoryPolicy.merging([older], into: [newer]).first?.metadata.title == "Newer")
}

@Test func historyOrderProgressValidationAndLimitAreDeterministic() {
    let tied = [
        YouTubeLocalHistoryEntry(metadata: makeLocalMetadata(1), firstPlayedAt: 1, lastPlayedAt: 10),
        YouTubeLocalHistoryEntry(metadata: makeLocalMetadata(0), firstPlayedAt: 1, lastPlayedAt: 10),
    ]
    #expect(YouTubeLocalHistoryPolicy.validated(tied).map(\.videoID) == [makeLocalID(0), makeLocalID(1)])

    let invalid = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(2),
        firstPlayedAt: 1,
        lastPlayedAt: 2,
        progress: YouTubeProgress(positionMs: 4_999, durationMs: 120_000, updatedAt: 2)
    )
    #expect(YouTubeLocalHistoryPolicy.validated([invalid]).first?.progress == nil)
    #expect(YouTubeLocalHistoryPolicy.validated([invalid]).count == 1)

    let entries = (0..<505).map {
        YouTubeLocalHistoryEntry(
            metadata: makeLocalMetadata($0),
            firstPlayedAt: TimeInterval($0),
            lastPlayedAt: TimeInterval($0)
        )
    }
    let limited = YouTubeLocalHistoryPolicy.validated(entries)
    #expect(limited.count == 500)
    #expect(limited.first?.videoID == makeLocalID(504))
    #expect(limited.last?.videoID == makeLocalID(5))
}

@Test func historyRecordingPreservesFirstPlayAndUpdatesValidProgress() {
    let existing = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(1, title: "Old"),
        firstPlayedAt: 5,
        lastPlayedAt: 10
    )
    let recorded = YouTubeLocalHistoryPolicy.recording(
        metadata: makeLocalMetadata(1, title: "New"),
        at: 20,
        in: [existing]
    )
    #expect(recorded.first?.firstPlayedAt == 5)
    #expect(recorded.first?.lastPlayedAt == 20)
    #expect(recorded.first?.metadata.title == "New")

    let unknownFirstPlay = YouTubeLocalHistoryEntry(
        metadata: makeLocalMetadata(2, title: "Migrated"),
        firstPlayedAt: 0,
        lastPlayedAt: 0
    )
    let dated = YouTubeLocalHistoryPolicy.recording(
        metadata: makeLocalMetadata(2, title: "Played"),
        at: 20,
        in: [unknownFirstPlay]
    )
    #expect(dated.first?.firstPlayedAt == 20)
    #expect(dated.first?.lastPlayedAt == 20)

    let updated = YouTubeLocalHistoryPolicy.updatingProgress(
        makeLocalProgress(1, updatedAt: 21),
        for: makeLocalID(1),
        in: recorded
    )
    #expect(updated.first?.progress?.updatedAt == 21)
    #expect(updated.first?.lastPlayedAt == 20)
}

@Test func watchLaterAddRemoveDeduplicateAndEvictOldest() {
    let first = YouTubeLocalWatchLaterEntry(metadata: makeLocalMetadata(1, title: "Existing"), addedAt: 1)
    let added = YouTubeLocalWatchLaterPolicy.adding(
        metadata: makeLocalMetadata(1, title: "Duplicate"),
        at: 2,
        to: [first]
    )
    #expect(added.count == 1)
    #expect(added.first?.metadata.title == "Existing")

    let withSecond = YouTubeLocalWatchLaterPolicy.adding(metadata: makeLocalMetadata(2), at: 2, to: added)
    #expect(withSecond.map(\.videoID) == [makeLocalID(1), makeLocalID(2)])
    #expect(YouTubeLocalWatchLaterPolicy.removing(makeLocalID(1), from: withSecond).map(\.videoID) == [makeLocalID(2)])

    let full = (0..<500).map {
        YouTubeLocalWatchLaterEntry(metadata: makeLocalMetadata($0), addedAt: TimeInterval($0))
    }
    let limited = YouTubeLocalWatchLaterPolicy.adding(metadata: makeLocalMetadata(500), at: 500, to: full)
    #expect(limited.count == 500)
    #expect(!limited.contains { $0.videoID == makeLocalID(0) })
    #expect(limited.first?.videoID == makeLocalID(1))
    #expect(limited.last?.videoID == makeLocalID(500))
}

@Test func watchLaterFocusMovesToNextThenPreviousOccurrence() {
    let entries = [1, 2, 3].map {
        YouTubeLocalWatchLaterEntry(metadata: makeLocalMetadata($0), addedAt: TimeInterval($0))
    }

    #expect(YouTubeLocalWatchLaterPolicy.focusID(afterRemoving: makeLocalID(1), from: entries) == makeLocalID(2))
    #expect(YouTubeLocalWatchLaterPolicy.focusID(afterRemoving: makeLocalID(2), from: entries) == makeLocalID(3))
    #expect(YouTubeLocalWatchLaterPolicy.focusID(afterRemoving: makeLocalID(3), from: entries) == makeLocalID(2))
    #expect(YouTubeLocalWatchLaterPolicy.focusID(afterRemoving: makeLocalID(1), from: Array(entries.prefix(1))) == nil)
    #expect(YouTubeLocalWatchLaterPolicy.focusID(afterRemoving: makeLocalID(9), from: entries) == makeLocalID(1))
}

@Test func metadataRejectsSignedAndNonHTTPSThumbnails() {
    #expect(YouTubeLocalVideoMetadata.validatedThumbnailURL("https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg") != nil)
    #expect(YouTubeLocalVideoMetadata.validatedThumbnailURL("https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg?sig=secret") == nil)
    #expect(YouTubeLocalVideoMetadata.validatedThumbnailURL("http://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg") == nil)
    #expect(YouTubeLocalVideoMetadata.validatedThumbnailURL("https://user:secret@i.ytimg.com/image.jpg") == nil)
}

@Test func searchHistoryNormalizesDeduplicatesAndLimits() {
    let queries = YouTubeLocalSearchHistory.validated(["  daft   punk ", "Daft Punk", "one more time"])
    #expect(queries == ["daft punk", "one more time"])

    let remembered = YouTubeLocalSearchHistory.remembering("ONE   MORE TIME", in: queries)
    #expect(remembered == ["ONE MORE TIME", "daft punk"])

    let full = (0..<50).map { "query \($0)" }
    let limited = YouTubeLocalSearchHistory.remembering("new query", in: full)
    #expect(limited.count == 50)
    #expect(limited.first == "new query")
    #expect(!limited.contains("query 49"))
    #expect(YouTubeLocalSearchHistory.remembering(String(repeating: "a", count: 201), in: full) == full)
}
