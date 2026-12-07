import Testing
@testable import EnglobeDCore

@Test func seasonProgressPartialAndComplete() {
    let episodes: [(id: String, season: Int)] = [
        ("a:1:1", 1), ("a:1:2", 1), ("a:1:3", 1),
        ("a:2:1", 2), ("a:2:2", 2),
    ]
    let flags = [true, true, false, true, true]
    let bySeason = SeasonProgressCalculator.bySeason(episodes: episodes, flags: flags)
    #expect(bySeason[1] == SeasonProgress(watched: 2, total: 3))
    #expect(bySeason[1]?.isComplete == false)
    #expect(abs((bySeason[1]?.fraction ?? 0) - 2.0 / 3.0) < 0.001)
    #expect(bySeason[2] == SeasonProgress(watched: 2, total: 2))
    #expect(bySeason[2]?.isComplete == true)
}

@Test func seasonProgressEmptySeasonAbsent() {
    let bySeason = SeasonProgressCalculator.bySeason(episodes: [], flags: [])
    #expect(bySeason.isEmpty)
}

@Test func seasonProgressSeasonZeroExcludedFromSeriesTotal() {
    let episodes: [(id: String, season: Int)] = [
        ("a:0:1", 0), ("a:0:2", 0),
        ("a:1:1", 1), ("a:1:2", 1),
    ]
    let flags = [true, true, true, false]
    let bySeason = SeasonProgressCalculator.bySeason(episodes: episodes, flags: flags)
    #expect(bySeason[0] == SeasonProgress(watched: 2, total: 2))
    #expect(bySeason[1] == SeasonProgress(watched: 1, total: 2))
    let series = SeasonProgressCalculator.seriesTotal(episodes: episodes, flags: flags)
    #expect(series == SeasonProgress(watched: 1, total: 2))
}

@Test func seasonProgressShortFlagsCountAsUnwatched() {
    let episodes: [(id: String, season: Int)] = [
        ("a:1:1", 1), ("a:1:2", 1), ("a:1:3", 1),
    ]
    let flags = [true]
    let bySeason = SeasonProgressCalculator.bySeason(episodes: episodes, flags: flags)
    #expect(bySeason[1] == SeasonProgress(watched: 1, total: 3))
}

@Test func seasonProgressSeriesTotalNilWithoutRegularEpisodes() {
    let episodes: [(id: String, season: Int)] = [("a:0:1", 0)]
    let flags = [true]
    #expect(SeasonProgressCalculator.seriesTotal(episodes: episodes, flags: flags) == nil)
}
