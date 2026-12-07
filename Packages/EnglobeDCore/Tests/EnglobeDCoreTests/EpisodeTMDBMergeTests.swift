import Testing
@testable import EnglobeDCore

@Test func episodeMergeKeepsIdAndSkipsEmptyTMDB() {
    let base = EpisodeDisplayFields(
        id: "tt1:1:2",
        name: "Cinemeta",
        overview: "EN",
        stillURL: "https://poster/series.jpg",
        runtimeMinutes: nil
    )
    let merged = EpisodeTMDBMerge.apply(
        base: base,
        tmdbName: "",
        tmdbOverview: nil,
        tmdbStillURL: "https://still/ep.jpg",
        tmdbRuntimeMinutes: 42,
        seriesPosterURL: "https://poster/series.jpg"
    )
    #expect(merged?.id == "tt1:1:2")
    #expect(merged?.name == "Cinemeta")
    #expect(merged?.overview == "EN")
    #expect(merged?.stillURL == "https://still/ep.jpg")
    #expect(merged?.runtimeMinutes == 42)
}

@Test func episodeMergeDoesNotOverwriteFilledStill() {
    let base = EpisodeDisplayFields(
        id: "tt1:1:1",
        name: "One",
        stillURL: "https://still/own.jpg",
        runtimeMinutes: 50
    )
    let merged = EpisodeTMDBMerge.apply(
        base: base,
        tmdbName: "Un",
        tmdbOverview: "FR",
        tmdbStillURL: "https://still/tmdb.jpg",
        tmdbRuntimeMinutes: 55,
        seriesPosterURL: "https://poster/series.jpg"
    )
    #expect(merged?.name == "Un")
    #expect(merged?.overview == "FR")
    #expect(merged?.stillURL == "https://still/own.jpg")
    #expect(merged?.runtimeMinutes == 50)
}

@Test func episodeMergeReturnsNilWhenIdentical() {
    let base = EpisodeDisplayFields(
        id: "tt1:1:3",
        name: "Same",
        overview: "Text",
        stillURL: "https://still/a.jpg",
        runtimeMinutes: 30
    )
    let merged = EpisodeTMDBMerge.apply(
        base: base,
        tmdbName: "Same",
        tmdbOverview: "Text",
        tmdbStillURL: "https://still/other.jpg",
        tmdbRuntimeMinutes: 99,
        seriesPosterURL: "https://poster/series.jpg"
    )
    #expect(merged == nil)
}

@Test func episodeMergeReplacesSeriesPosterStill() {
    let series = "https://poster/series.jpg"
    let base = EpisodeDisplayFields(id: "tt1:1:4", name: "Ep", stillURL: series)
    let merged = EpisodeTMDBMerge.apply(
        base: base,
        tmdbName: nil,
        tmdbOverview: nil,
        tmdbStillURL: "https://still/fr.jpg",
        tmdbRuntimeMinutes: nil,
        seriesPosterURL: series
    )
    #expect(merged?.stillURL == "https://still/fr.jpg")
    #expect(merged?.id == "tt1:1:4")
}
