import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func shuffleStoresTheWholeOriginalOrderAndRestoresDuplicateOccurrences() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(9, queueEntryID: "current"),
        upNext: [
            makeLocalSong(1, title: "First", queueEntryID: "duplicate-1"),
            makeLocalSong(2, queueEntryID: "second"),
            makeLocalSong(1, title: "Second", queueEntryID: "duplicate-2"),
            makeLocalSong(3, queueEntryID: "third"),
        ],
        history: [
            makeLocalSong(8, queueEntryID: "history-new"),
            makeLocalSong(7, queueEntryID: "history-old"),
        ]
    )

    let shuffled = YouTubeMusicQueuePolicy.applyingShuffle(true, to: queue, random: { _ in 0 })

    #expect(shuffled.originalQueueIDs == [
        "history-old", "history-new", "current",
        "duplicate-1", "second", "duplicate-2", "third",
    ])
    #expect(shuffled.upNext.map(\.queueEntryID) == ["second", "duplicate-2", "third", "duplicate-1"])
    #expect(shuffled.upNext.map(\.videoID) == [makeLocalID(2), makeLocalID(1), makeLocalID(3), makeLocalID(1)])
    #expect(shuffled.upNext.map(\.title) == ["Song 2", "Second", "Song 3", "First"])

    let restored = YouTubeMusicQueuePolicy.applyingShuffle(false, to: shuffled)

    #expect(restored.upNext.map(\.queueEntryID) == ["duplicate-1", "second", "duplicate-2", "third"])
    #expect(restored.upNext.map(\.title) == ["First", "Song 2", "Second", "Song 3"])
    #expect(restored.current == queue.current)
    #expect(restored.history == queue.history)
    #expect(restored.originalQueueIDs == nil)
}

@Test func presetOriginalOrderSurvivesShuffleAndRestoresExactly() {
    let track1 = makeLocalSong(1, queueEntryID: "track-1")
    let track2 = makeLocalSong(2, queueEntryID: "track-2")
    let track3 = makeLocalSong(3, queueEntryID: "track-3")
    let track4 = makeLocalSong(4, queueEntryID: "track-4")
    let queue = YouTubeMusicQueueSnapshot(
        current: track3,
        upNext: [track1, track4, track2],
        history: [],
        originalQueueIDs: ["track-1", "track-2", "track-3", "track-4"]
    )

    let shuffled = YouTubeMusicQueuePolicy.applyingShuffle(true, to: queue, random: { _ in 0 })

    #expect(shuffled.originalQueueIDs == ["track-1", "track-2", "track-3", "track-4"])
    #expect(shuffled.current?.queueEntryID == "track-3")
    #expect(shuffled.history == queue.history)
    #expect(shuffled.upNext.map(\.queueEntryID) == ["track-4", "track-2", "track-1"])
    #expect(shuffled.upNext.count == queue.upNext.count)
    #expect(Set(shuffled.upNext.map(\.queueEntryID)) == Set(["track-1", "track-4", "track-2"]))

    let restored = YouTubeMusicQueuePolicy.applyingShuffle(false, to: shuffled)

    #expect(restored.upNext.map(\.queueEntryID) == ["track-1", "track-2", "track-4"])
    #expect(restored.current?.queueEntryID == "track-3")
    #expect(restored.history == queue.history)
    #expect(restored.originalQueueIDs == nil)
    #expect(restored.upNext.allSatisfy { song in
        ["track-1", "track-2", "track-3", "track-4"].contains(song.queueEntryID)
    })
}

@Test func presetOriginalOrderKeepsDuplicateOccurrencesDistinctThroughShuffleRestore() {
    let first = makeLocalSong(1, title: "First", queueEntryID: "dup-1")
    let second = makeLocalSong(1, title: "Second", queueEntryID: "dup-2")
    let third = makeLocalSong(2, queueEntryID: "track-3")
    let queue = YouTubeMusicQueueSnapshot(
        current: third,
        upNext: [first, second],
        history: [],
        originalQueueIDs: ["dup-1", "dup-2", "track-3"]
    )

    let shuffled = YouTubeMusicQueuePolicy.applyingShuffle(true, to: queue, random: { _ in 0 })

    #expect(shuffled.originalQueueIDs == ["dup-1", "dup-2", "track-3"])
    #expect(shuffled.upNext.map(\.queueEntryID) == ["dup-2", "dup-1"])

    let restored = YouTubeMusicQueuePolicy.applyingShuffle(false, to: shuffled)

    #expect(restored.upNext.map(\.queueEntryID) == ["dup-1", "dup-2"])
    #expect(restored.upNext.map(\.videoID) == [makeLocalID(1), makeLocalID(1)])
    #expect(restored.upNext.map(\.title) == ["First", "Second"])
    #expect(restored.current?.queueEntryID == "track-3")
}

@Test func addingDuringPresetShuffleKeepsOriginalOrderAndAppendsNewOccurrence() throws {
    let a = makeLocalSong(1, queueEntryID: "a")
    let b = makeLocalSong(2, queueEntryID: "b")
    let c = makeLocalSong(3, queueEntryID: "c")
    let queue = YouTubeMusicQueueSnapshot(
        current: b,
        upNext: [a, c],
        history: [],
        originalQueueIDs: ["a", "b", "c"]
    )

    let shuffled = YouTubeMusicQueuePolicy.applyingShuffle(true, to: queue, random: { _ in 0 })
    #expect(shuffled.upNext.map(\.queueEntryID) == ["c", "a"])
    #expect(shuffled.originalQueueIDs == ["a", "b", "c"])

    let added = makeLocalSong(4, queueEntryID: "before-regeneration")
    let updated = YouTubeMusicQueueEditor.adding(added, insertion: .append, to: shuffled)
    let newOccurrence = try #require(updated.upNext.last)
    let newID = newOccurrence.queueEntryID

    #expect(newID != added.queueEntryID)
    #expect(updated.current?.queueEntryID == "b")
    #expect(updated.upNext.map(\.queueEntryID) == ["c", "a", newID])
    #expect(updated.originalQueueIDs == ["a", "b", "c", newID])
    #expect(Set(updated.upNext.map(\.queueEntryID)) == Set(["c", "a", newID]))
}

@Test func originalOrderReconciliationKeepsHistoryAndAppendsNewOccurrences() {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(2, queueEntryID: "current"),
        upNext: [
            makeLocalSong(3, queueEntryID: "next"),
            makeLocalSong(4, queueEntryID: "added"),
        ],
        history: [makeLocalSong(1, queueEntryID: "played")],
        originalQueueIDs: ["played", "current", "next", "removed"]
    )

    let reconciled = YouTubeMusicQueuePolicy.reconcilingOriginalOrder(queue)

    #expect(reconciled.originalQueueIDs == ["played", "current", "next", "added"])
}

@Test func shuffleRoundTripPreservesOriginalOrderInCodableSnapshot() throws {
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "next")],
        originalQueueIDs: ["current", "next"]
    )

    let data = try JSONEncoder().encode(queue)
    let decoded = try JSONDecoder().decode(YouTubeMusicQueueSnapshot.self, from: data)

    #expect(decoded == queue)
}

@Test func repeatModeCyclesAndRepeatActionsRespectAutoplay() {
    #expect(YouTubeMusicQueuePolicy.nextRepeatMode(.off) == .all)
    #expect(YouTubeMusicQueuePolicy.nextRepeatMode(.all) == .one)
    #expect(YouTubeMusicQueuePolicy.nextRepeatMode(.one) == .off)

    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .off, hasNext: true, hasHistory: true, autoplay: false) == .stop)
    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .off, hasNext: true, hasHistory: true, autoplay: true) == .next)
    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .off, hasNext: false, hasHistory: true, autoplay: true) == .stop)
    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .all, hasNext: true, hasHistory: false, autoplay: false) == .next)
    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .all, hasNext: false, hasHistory: true, autoplay: false) == .restartQueue)
    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .all, hasNext: false, hasHistory: false, autoplay: false) == .replayCurrent)
    #expect(YouTubeMusicQueuePolicy.repeatAction(mode: .one, hasNext: true, hasHistory: true, autoplay: false) == .replayCurrent)
}

@Test func sleepTimerAcceptsOnlySupportedDurationsAndClampsRemainingTime() throws {
    let now = Date(timeIntervalSince1970: 1_000)
    let deadline = try #require(YouTubeMusicSleepTimerPolicy.deadline(minutes: 15, now: now))

    #expect(YouTubeMusicSleepTimerPolicy.allowedMinutes == [15, 30, 45, 60, 90])
    #expect(deadline == now.addingTimeInterval(900))
    #expect(YouTubeMusicSleepTimerPolicy.deadline(minutes: 0, now: now) == nil)
    #expect(YouTubeMusicSleepTimerPolicy.deadline(minutes: 20, now: now) == nil)
    #expect(YouTubeMusicSleepTimerPolicy.remainingSeconds(deadline: deadline, now: now) == 900)
    #expect(YouTubeMusicSleepTimerPolicy.remainingSeconds(
        deadline: deadline,
        now: now.addingTimeInterval(1_000)
    ) == 0)
    #expect(YouTubeMusicSleepTimerPolicy.remainingSeconds(deadline: nil, now: now) == 0)
}

@Test func musicSettingsRoundTripAndValidateIndependentDefaults() throws {
    let defaults = YouTubeLocalSettings()
    #expect(defaults.youtubeMusicShuffle == false)
    #expect(defaults.youtubeMusicRepeat == .off)
    #expect(defaults.youtubeMusicPlaybackRate == 1)
    #expect(defaults.youtubeMusicPreferredQualityItag == nil)
    #expect(defaults.youtubeMusicPrefetchNext == false)
    #expect(YouTubeLocalSettings.supportedMusicPlaybackRates == [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2])

    var configured = defaults
    configured.youtubeMusicShuffle = true
    configured.youtubeMusicRepeat = .one
    configured.youtubeMusicPlaybackRate = 1.5
    configured.youtubeMusicPreferredQualityItag = 136
    configured.youtubeMusicPrefetchNext = true
    configured.youtubePreferredQualityItag = 160

    let data = try JSONEncoder().encode(configured)
    let decoded = try JSONDecoder().decode(YouTubeLocalSettings.self, from: data)

    #expect(decoded == configured)
    #expect(decoded.youtubeMusicPreferredQualityItag == 136)
    #expect(decoded.youtubeMusicPrefetchNext)
    #expect(decoded.youtubePreferredQualityItag == 160)
    try decoded.validate()

    var invalid = configured
    invalid.youtubeMusicPlaybackRate = 3
    #expect(invalid.clamped().youtubeMusicPlaybackRate == 1)
    #expect(throws: YouTubeLocalDataError.invalidSettings) { try invalid.validate() }
}
