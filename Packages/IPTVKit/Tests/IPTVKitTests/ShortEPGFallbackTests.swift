import Testing
@testable import IPTVKit

@Test func shortEPGFallbackCapsAtTwelveInOrder() {
    let ids = (1...20).map { "ch\($0)" }
    let chosen = IPTVShortEPGFallback.channelIds(
        kind: .xtream,
        orderedIds: ids,
        coveredIds: [],
        circuitOpen: false
    )
    #expect(chosen.count == IPTVShortEPGFallback.maxChannels)
    #expect(IPTVShortEPGFallback.maxChannels == 12)
    #expect(chosen == Array(ids.prefix(12)))
}

@Test func shortEPGFallbackSkipsCoveredIdsWithoutConsumingCap() {
    let ids = (1...15).map { "ch\($0)" }
    let covered: Set<String> = ["ch1", "ch2", "ch8"]
    let chosen = IPTVShortEPGFallback.channelIds(
        kind: .xtream,
        orderedIds: ids,
        coveredIds: covered,
        circuitOpen: false
    )
    #expect(chosen.count == 12)
    #expect(chosen == ["ch3", "ch4", "ch5", "ch6", "ch7", "ch9", "ch10", "ch11", "ch12", "ch13", "ch14", "ch15"])
    #expect(covered.isDisjoint(with: chosen))
}

@Test func shortEPGFallbackExcludesM3U() {
    let chosen = IPTVShortEPGFallback.channelIds(
        kind: .m3u,
        orderedIds: ["a", "b", "c"],
        coveredIds: [],
        circuitOpen: false
    )
    #expect(chosen.isEmpty)
}

@Test func shortEPGFallbackExcludesWhenCircuitOpen() {
    let chosen = IPTVShortEPGFallback.channelIds(
        kind: .xtream,
        orderedIds: ["a", "b", "c"],
        coveredIds: [],
        circuitOpen: true
    )
    #expect(chosen.isEmpty)
}
