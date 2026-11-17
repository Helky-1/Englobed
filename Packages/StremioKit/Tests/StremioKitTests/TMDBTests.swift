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
    let url = LiveTMDBService.imageURL("/abc.jpg", size: "w500")
    #expect(url?.absoluteString == "https://image.tmdb.org/t/p/w500/abc.jpg")
}

@Test func tmdbPreferredSeasonPosterPrefersFrench() {
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/en.jpg", language: "en", vote: 9),
        (path: "/fr.jpg", language: "fr", vote: 1),
        (path: "/xx.jpg", language: nil, vote: 10),
    ])
    #expect(path == "/fr.jpg")
}

@Test func tmdbPreferredSeasonPosterFallsBackToEnglish() {
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/de.jpg", language: "de", vote: 8),
        (path: "/en.jpg", language: "en", vote: 2),
    ])
    #expect(path == "/en.jpg")
}

@Test func tmdbSeasonPosterMapUsesDocumentedPosterPath() {
    // Exemple doc TMDB `/tv/1399` — seasons[].poster_path → image.tmdb.org/t/p/w500…
    let map = LiveTMDBService.seasonPosterMap(paths: [
        (season: 0, posterPath: "/kMTcwNRfFKCZ0O2OaBZS0nZ2AIe.jpg"),
        (season: 1, posterPath: "/wgfKiqzuMrFIkU1M68DDDY8kGC1.jpg"),
        (season: 2, posterPath: "/9xfNkPwDOqyeUvfNhs1XlWA0esP.jpg"),
        (season: 8, posterPath: "/3OcQhbrecf4F4pYss2gSirTGPvD.jpg"),
        (season: 9, posterPath: nil),
    ])
    #expect(map.count == 4)
    #expect(map[1]?.absoluteString == "https://image.tmdb.org/t/p/w500/wgfKiqzuMrFIkU1M68DDDY8kGC1.jpg")
    #expect(map[8]?.absoluteString == "https://image.tmdb.org/t/p/w500/3OcQhbrecf4F4pYss2gSirTGPvD.jpg")
    #expect(map[9] == nil)
}
