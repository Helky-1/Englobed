import Foundation
import Testing
@testable import EnglobeDCore

@Test func normalizeIMDbVariants() {
    #expect(IntroDBQueryResolve.normalizeIMDb("tt0137523") == "tt0137523")
    #expect(IntroDBQueryResolve.normalizeIMDb("TT0137523") == "tt0137523")
    #expect(IntroDBQueryResolve.normalizeIMDb("tt0137523:1:2") == "tt0137523")
    #expect(IntroDBQueryResolve.normalizeIMDb("  tt1234567  ") == "tt1234567")
    #expect(IntroDBQueryResolve.normalizeIMDb("tt123") == nil)
    #expect(IntroDBQueryResolve.normalizeIMDb("kitsu:123") == nil)
}

@Test func movieAndEpisodeQueries() {
    let movie = IntroDBQueryResolve.makeQuery(
        imdbID: "tt0137523", isMovie: true, isEpisode: false,
        parentIndex: nil, index: nil, videoID: nil
    )
    #expect(movie?.cacheKey == "tt0137523")
    #expect(movie?.isMovie == true)

    let episode = IntroDBQueryResolve.makeQuery(
        imdbID: "tt0944947", isMovie: false, isEpisode: true,
        parentIndex: 1, index: 2, videoID: "tt0944947:1:2"
    )
    #expect(episode?.cacheKey == "tt0944947:1:2")
    #expect(episode?.season == 1 && episode?.episode == 2)
}

@Test func seasonZeroRejected() {
    let q = IntroDBQueryResolve.makeQuery(
        imdbID: "tt0944947", isMovie: false, isEpisode: true,
        parentIndex: 0, index: 1, videoID: nil
    )
    #expect(q == nil)
}

@Test func kitsuMalWithoutIMDbYieldNilQuery() {
    #expect(IntroDBQueryResolve.normalizeIMDb("kitsu:42") == nil)
    #expect(IntroDBQueryResolve.normalizeIMDb("mal:99") == nil)
    #expect(IntroDBQueryResolve.externalKind(from: "kitsu:42")?.0 == .kitsu)
    #expect(IntroDBQueryResolve.externalKind(from: "mal:99")?.0 == .mal)
    #expect(IntroDBQueryResolve.tmdbNumericID(from: "tmdb:550") == 550)
    let q = IntroDBQueryResolve.makeQuery(
        imdbID: nil, isMovie: true, isEpisode: false,
        parentIndex: nil, index: nil, videoID: "kitsu:42"
    )
    #expect(q == nil)
}

@Test func malformedIdsRejected() {
    #expect(IntroDBQueryResolve.makeQuery(
        imdbID: "not-an-id", isMovie: true, isEpisode: false,
        parentIndex: nil, index: nil, videoID: nil
    ) == nil)
    #expect(IntroDBQueryResolve.episodeRef(parentIndex: nil, index: nil, fromVideoID: "tt1:abc:def") == nil)
}

@Test func absoluteAnimeSeasonDoubtRejected() {
    // Id seul avec saison absurde (>40) → doute, pas de requête.
    #expect(IntroDBQueryResolve.episodeRef(
        parentIndex: nil, index: nil, fromVideoID: "kitsu:123:142:1"
    ) == nil)
    // Saison > 50 refusée même avec parentIndex.
    #expect(IntroDBQueryResolve.episodeRef(
        parentIndex: 55, index: 1, fromVideoID: nil
    ) == nil)
}
