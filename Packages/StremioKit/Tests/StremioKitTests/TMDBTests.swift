import Foundation
import Testing
@testable import StremioKit

@Test func tmdbExtractsImdbOnly() {
    #expect(LiveTMDBService.imdbID(from: "tt0137523") == "tt0137523")
    #expect(LiveTMDBService.imdbID(from: "tt0137523:1:2") == "tt0137523")
    #expect(LiveTMDBService.imdbID(from: "kitsu:123") == nil)
    #expect(LiveTMDBService.imdbID(from: "mal:456") == nil)
    #expect(LiveTMDBService.imdbID(from: "tmdb:550") == nil)
}

@Test func tmdbExtractsNumericID() {
    #expect(LiveTMDBService.tmdbID(from: "tmdb:550") == 550)
    #expect(LiveTMDBService.tmdbID(from: "tmdb:1396:1:1") == 1396)
    #expect(LiveTMDBService.tmdbID(from: "tt0137523") == nil)
}

@Test func tmdbSeriesStatusMapsToFacts() {
    #expect(LiveTMDBService.seriesStatus("Ended") == "Ended")
    #expect(LiveTMDBService.seriesStatus("Returning Series") == "Continuing")
    #expect(LiveTMDBService.seriesStatus("Canceled") == "Ended")
    #expect(LiveTMDBService.seriesStatus(nil) == nil)
}

@Test func tmdbImageURL() {
    let url = LiveTMDBService.imageURL("/abc.jpg", size: "w342")
    #expect(url?.absoluteString == "https://image.tmdb.org/t/p/w342/abc.jpg")
}

@Test func tmdbPreferredSeasonPosterPrefersFrench() {
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/en.jpg", language: "en", vote: 9),
        (path: "/fr.jpg", language: "fr", vote: 1),
        (path: "/xx.jpg", language: nil, vote: 10),
    ])
    #expect(path == "/fr.jpg")
}

@Test func tmdbPreferredSeasonPosterKeepsSeriesIdenticalArt() {
    // Doublon série conservé — un trou est pire qu’un doublon.
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/series.jpg", language: "en", vote: 8),
    ])
    #expect(path == "/series.jpg")
}

@Test func tmdbPreferredSeasonPosterFallsBackToEnglish() {
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/de.jpg", language: "de", vote: 8),
        (path: "/en.jpg", language: "en", vote: 2),
    ])
    #expect(path == "/en.jpg")
}

@Test func tmdbPreferredSeasonPosterFromSeasonImagesFixture() {
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/wgfKiqzuMrFIkU1M68DDDY8kGC1.jpg", language: "en", vote: 5.514),
        (path: "/wNOdNgqoySuWbQk3F0QZjPKp8X7.jpg", language: "pt", vote: 5.384),
        (path: "/nzuu9H5De0zL687q2gmXxN9tfEQ.jpg", language: "fr", vote: 5.322),
        (path: "/ol7cqrxcyfGvYQCcFFwqq3JOskE.jpg", language: "fr", vote: 5.246),
    ])
    #expect(path == "/nzuu9H5De0zL687q2gmXxN9tfEQ.jpg")
}

@Test func tmdbSeasonsMissingPosterIncludesNullPaths() {
    let missing = LiveTMDBService.seasonsMissingPoster(paths: [
        (season: 0, posterPath: "/specials.jpg"),
        (season: 1, posterPath: nil),
        (season: 2, posterPath: "  "),
        (season: 3, posterPath: "/s3.jpg"),
    ])
    #expect(missing == [1, 2])
}

@Test func tmdbMissingSeasonNumbersSkipsPresent() {
    let missing = LiveTMDBService.missingSeasonNumbers(
        seasonNumbers: [0, 1, 2, 3],
        present: [1, 2]
    )
    #expect(missing == [0, 3])
}

@Test func tmdbSeasonPosterMapUsesW342() {
    let map = LiveTMDBService.seasonPosterMap(paths: [
        (season: 0, posterPath: "/kMTcwNRfFKCZ0O2OaBZS0nZ2AIe.jpg"),
        (season: 1, posterPath: "/wgfKiqzuMrFIkU1M68DDDY8kGC1.jpg"),
        (season: 9, posterPath: nil),
    ])
    #expect(map.count == 2)
    #expect(map[0]?.absoluteString == "https://image.tmdb.org/t/p/w342/kMTcwNRfFKCZ0O2OaBZS0nZ2AIe.jpg")
    #expect(map[1]?.absoluteString == "https://image.tmdb.org/t/p/w342/wgfKiqzuMrFIkU1M68DDDY8kGC1.jpg")
    #expect(map[9] == nil)
}

@Test func tmdbSeasonPosterMapHandlesSeasonZero() {
    let map = LiveTMDBService.seasonPosterMap(paths: [
        (season: 0, posterPath: "/specials.jpg"),
        (season: 1, posterPath: "/s1.jpg"),
    ])
    #expect(map[0]?.lastPathComponent == "specials.jpg")
    #expect(map[1]?.lastPathComponent == "s1.jpg")
}

@Test func tmdbSeasonImagesQueryIncludesImageLanguage() {
    let q = LiveTMDBService.seasonImagesQuery
    #expect(q["language"] == nil)
    #expect(q["include_image_language"] == "fr,en,null")
}

@Test func tmdbSeriesImageQueryHasNoLanguageFilter() {
    let q = LiveTMDBService.seriesImageQuery
    #expect(q["language"] == nil)
    #expect(q["include_image_language"] == "fr,en,null")
}

@Test func tmdbResolveSeasonPosterFallsBackToSeasonDetail() {
    // poster_path null côté TV details → /images vide → détail saison.
    let path = LiveTMDBService.resolveSeasonPosterPath(
        imagesPosters: [],
        seasonDetailPosterPath: "/from-season-detail.jpg"
    )
    #expect(path == "/from-season-detail.jpg")
}

@Test func tmdbResolveSeasonPosterPrefersImagesOverDetail() {
    let path = LiveTMDBService.resolveSeasonPosterPath(
        imagesPosters: [
            (path: "/from-images.jpg", language: "en", vote: 5),
        ],
        seasonDetailPosterPath: "/from-season-detail.jpg"
    )
    #expect(path == "/from-images.jpg")
}

@Test func tmdbDisplaySeasonPostersFallsBackToSeries() {
    let series = URL(string: "https://image.tmdb.org/t/p/w500/series.jpg")!
    let s1 = URL(string: "https://image.tmdb.org/t/p/w342/s1.jpg")!
    let map = LiveTMDBService.displaySeasonPosters(
        tmdbPosters: [1: s1],
        stremioSeasonNumbers: [0, 1, 2],
        seriesPoster: series
    )
    #expect(map[0] == series)
    #expect(map[1] == s1)
    #expect(map[2] == series)
}

@Test func tmdbDisplaySeasonPostersKeepsSeriesIdenticalSeasonArt() {
    let series = URL(string: "https://image.tmdb.org/t/p/w500/same.jpg")!
    let map = LiveTMDBService.displaySeasonPosters(
        tmdbPosters: [1: series],
        stremioSeasonNumbers: [1],
        seriesPoster: series
    )
    #expect(map[1] == series)
}

@Test func tmdbShouldNotCacheSeasonPostersAfterNetworkFailure() {
    #expect(LiveTMDBService.shouldPersistSeasonPosterCache(transportFailures: 0) == true)
    #expect(LiveTMDBService.shouldPersistSeasonPosterCache(transportFailures: 1) == false)
}

@Test func tmdbCoalesceSeasonPosterPrefersImagesPath() {
    #expect(
        LiveTMDBService.coalesceSeasonPosterPath(imagesPath: "/from-images.jpg", detailPosterPath: "/from-detail.jpg")
            == "/from-images.jpg"
    )
    #expect(
        LiveTMDBService.coalesceSeasonPosterPath(imagesPath: nil, detailPosterPath: "/from-detail.jpg")
            == "/from-detail.jpg"
    )
    #expect(
        LiveTMDBService.coalesceSeasonPosterPath(imagesPath: "  ", detailPosterPath: nil) == nil
    )
}

@Test func tmdbDisplaySeasonPosterURLsSurviveJSONRoundTrip() throws {
    let original = TMDBDisplay(
        title: "The Rings of Power",
        tmdbID: 84773,
        seasonPosterURLs: [
            1: URL(string: "https://image.tmdb.org/t/p/w342/umRaUV2ku9MMtEunMQt3uCO1OgE.jpg")!,
            2: URL(string: "https://image.tmdb.org/t/p/w342/yNcPTNvcWbWifW0XvQtbrThA0nt.jpg")!,
        ]
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(TMDBDisplay.self, from: data)
    #expect(decoded.tmdbID == 84773)
    #expect(decoded.seasonPosterURLs?[1]?.absoluteString == original.seasonPosterURLs?[1]?.absoluteString)
    #expect(decoded.seasonPosterURLs?[2]?.absoluteString == original.seasonPosterURLs?[2]?.absoluteString)
    #expect(decoded.seasonPosterURLs?.count == 2)
}
