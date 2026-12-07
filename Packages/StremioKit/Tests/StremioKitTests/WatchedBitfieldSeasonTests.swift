import Testing
@testable import StremioKit

@Test func markingSeasonSetsOnlyTargetSeason() throws {
    let ids = [
        "tt1:0:1", "tt1:0:2",
        "tt1:1:1", "tt1:1:2", "tt1:1:3",
        "tt1:2:1", "tt1:2:2",
    ]
    let initial = [false, true, true, false, false, true, false]
    let raw = WatchedBitfield.encode(watchedFlags: initial, episodeIDs: ids)

    let marked = try #require(
        WatchedBitfield.markingSeason(raw: raw, episodeIDs: ids, inSeason: 1, watched: true)
    )
    let flags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(marked), episodeIDs: ids)
    #expect(flags == [false, true, true, true, true, true, false])

    let cleared = try #require(
        WatchedBitfield.markingSeason(raw: marked, episodeIDs: ids, inSeason: 1, watched: false)
    )
    let clearedFlags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(cleared), episodeIDs: ids)
    #expect(clearedFlags == [false, true, false, false, false, true, false])
}

@Test func markingSeasonZeroLeavesOtherSeasonsIntact() throws {
    let ids = ["tt1:0:1", "tt1:0:2", "tt1:1:1"]
    let raw = WatchedBitfield.encode(watchedFlags: [false, false, true], episodeIDs: ids)
    let marked = try #require(
        WatchedBitfield.markingSeason(raw: raw, episodeIDs: ids, inSeason: 0, watched: true)
    )
    let flags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(marked), episodeIDs: ids)
    #expect(flags == [true, true, true])
}

@Test func markingSeasonNilOrEmptyRaw() throws {
    let ids = ["tt1:1:1", "tt1:1:2", "tt1:2:1"]
    let fromNil = try #require(
        WatchedBitfield.markingSeason(raw: nil, episodeIDs: ids, inSeason: 1, watched: true)
    )
    let flags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(fromNil), episodeIDs: ids)
    #expect(flags == [true, true, false])

    #expect(WatchedBitfield.markingSeason(raw: "x", episodeIDs: [], inSeason: 1, watched: true) == "x")
}

@Test func markingSeasonAbsentSeasonReencodesUnchangedFlags() throws {
    let ids = ["tt1:1:1", "tt1:1:2"]
    let raw = WatchedBitfield.encode(watchedFlags: [true, false], episodeIDs: ids)
    let marked = try #require(
        WatchedBitfield.markingSeason(raw: raw, episodeIDs: ids, inSeason: 9, watched: true)
    )
    let flags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(marked), episodeIDs: ids)
    #expect(flags == [true, false])
}

@Test func markingSeasonRoundTripParseMarkRealign() throws {
    let ids = ["tt1:1:1", "tt1:1:2", "tt1:2:1", "tt1:2:2"]
    let raw = WatchedBitfield.encode(watchedFlags: [true, false, false, true], episodeIDs: ids)
    let marked = try #require(
        WatchedBitfield.markingSeason(raw: raw, episodeIDs: ids, inSeason: 2, watched: true)
    )
    let parsed = try #require(WatchedBitfield.parse(marked))
    let flags = WatchedBitfield.realign(parsed: parsed, episodeIDs: ids)
    #expect(flags == [true, false, true, true])
    // Ancre = dernier true (dernier épisode).
    #expect(parsed.anchorVideoID == "tt1:2:2")
    #expect(parsed.anchorLength == 4)
}
