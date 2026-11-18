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

@Test func tmdbPreferredSeasonPosterFromSeasonImagesFixture() {
    // Extrait doc/réponse `/tv/{id}/season/{n}/images` (id saison 3624) — ne pas prendre le 1er `en`.
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/wgfKiqzuMrFIkU1M68DDDY8kGC1.jpg", language: "en", vote: 5.514),
        (path: "/wNOdNgqoySuWbQk3F0QZjPKp8X7.jpg", language: "pt", vote: 5.384),
        (path: "/nzuu9H5De0zL687q2gmXxN9tfEQ.jpg", language: "fr", vote: 5.322),
        (path: "/ol7cqrxcyfGvYQCcFFwqq3JOskE.jpg", language: "fr", vote: 5.246),
    ])
    #expect(path == "/nzuu9H5De0zL687q2gmXxN9tfEQ.jpg")
}

@Test func tmdbMissingSeasonNumbersFillsHolesOnly() {
    // Map partielle (ex. S1/S2 OK, S3 null) → seules les absentes partent sur `/season/{n}/images`.
    let missing = LiveTMDBService.missingSeasonNumbers(
        seasonNumbers: [0, 1, 2, 3],
        present: [1, 2]
    )
    #expect(missing == [0, 3])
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

@Test func tmdbSeasonPosterMapRingsOfPower84773() {
    // Fixture `/tv/84773` (The Rings of Power) — seasons[].poster_path (réponse TV details).
    // CDN vérifié 200 : image.tmdb.org/t/p/w500{path}
    let map = LiveTMDBService.seasonPosterMap(paths: [
        (season: 0, posterPath: "/friNlTnLbsg38DRnUYLfKLdLBJE.jpg"),
        (season: 1, posterPath: "/umRaUV2ku9MMtEunMQt3uCO1OgE.jpg"),
        (season: 2, posterPath: "/yNcPTNvcWbWifW0XvQtbrThA0nt.jpg"),
        (season: 3, posterPath: nil), // peut être null selon fraîcheur catalogue
    ])
    #expect(map.count == 3)
    #expect(map[0]?.absoluteString == "https://image.tmdb.org/t/p/w500/friNlTnLbsg38DRnUYLfKLdLBJE.jpg")
    #expect(map[1]?.absoluteString == "https://image.tmdb.org/t/p/w500/umRaUV2ku9MMtEunMQt3uCO1OgE.jpg")
    #expect(map[2]?.absoluteString == "https://image.tmdb.org/t/p/w500/yNcPTNvcWbWifW0XvQtbrThA0nt.jpg")
    #expect(map[3] == nil)
}

@Test func tmdbDisplaySeasonPosterURLsSurviveJSONRoundTrip() throws {
    // Cache disque enrich : [Int: URL] doit survivre encode/decode, sinon DetailView retombe sur l’affiche série.
    let original = TMDBDisplay(
        title: "The Rings of Power",
        tmdbID: 84773,
        seasonPosterURLs: [
            1: URL(string: "https://image.tmdb.org/t/p/w500/umRaUV2ku9MMtEunMQt3uCO1OgE.jpg")!,
            2: URL(string: "https://image.tmdb.org/t/p/w500/yNcPTNvcWbWifW0XvQtbrThA0nt.jpg")!,
        ]
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(TMDBDisplay.self, from: data)
    #expect(decoded.tmdbID == 84773)
    #expect(decoded.seasonPosterURLs?[1]?.absoluteString == original.seasonPosterURLs?[1]?.absoluteString)
    #expect(decoded.seasonPosterURLs?[2]?.absoluteString == original.seasonPosterURLs?[2]?.absoluteString)
    #expect(decoded.seasonPosterURLs?.count == 2)
}
