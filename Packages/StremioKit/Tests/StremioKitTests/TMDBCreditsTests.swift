import Foundation
import Testing
@testable import StremioKit

private func creditsFixture(_ name: String) throws -> Data {
    let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
        ?? Bundle.module.url(forResource: name, withExtension: "json")
    guard let url else { throw StremioAPIError(message: "fixture manquante: \(name)") }
    return try Data(contentsOf: url)
}

@Test func tmdbMovieDetailQueryAppendsCredits() {
    let query = LiveTMDBService.movieDetailQuery
    #expect(query["language"] == "fr-FR")
    #expect(query["append_to_response"] == "credits,release_dates,recommendations")
    #expect(LiveTMDBService.enrichCachePrefix == "v11")
}

@Test func tmdbMovieCreditsDecodeFixedResponse() throws {
    let detail = try JSONDecoder().decode(
        LiveTMDBService.MovieDetail.self,
        from: try creditsFixture("movie_credits")
    )
    let service = LiveTMDBService(tokenProvider: { nil }, cacheDirectory: nil)
    var display = TMDBDisplay()
    service.applyMovieCredits(from: detail, to: &display)

    #expect(display.directors == ["Director One"])
    #expect(display.writers == ["Writer One", "Writer Two"])
    #expect(display.actors?.count == 15)
    #expect(display.actors?.first?.name == "Actor 01")
    #expect(display.actors?.first?.role == "Role 01")
    #expect(display.actors?.first?.imageURL?.absoluteString == "https://image.tmdb.org/t/p/w185/actor01.jpg")
    #expect(display.actors?.last?.name == "Actor 15")
    #expect(display.officialRating == "12")
    #expect(display.releaseDate == "2024-05-17")
    #expect(display.country == "France, USA")
    #expect(display.originalTitle == "Original Film")
    #expect(display.recommendations?.count == 12)
    #expect(display.recommendations?.first?.id == "tmdb:101")
    #expect(display.recommendations?.first?.posterURL?.absoluteString == "https://image.tmdb.org/t/p/w500/rec01.jpg")
    #expect(display.recommendations?[1].type == "series")
    #expect(display.recommendations?[1].year == 2022)
    #expect(display.recommendations?[1].rating == nil)
    #expect(display.recommendations?.last?.id == "tmdb:112")
}

@Test func tmdbCreditUsesLatinOriginalNameForNonLatinScripts() {
    #expect(
        LiveTMDBService.creditDisplayName(name: "Иван Иванов", originalName: "Ivan Ivanov")
            == "Ivan Ivanov"
    )
    #expect(LiveTMDBService.creditDisplayName(name: "李小龍", originalName: "Bruce Lee") == "Bruce Lee")
    #expect(LiveTMDBService.creditDisplayName(name: "Actor 01", originalName: "Original Actor") == "Actor 01")
    #expect(LiveTMDBService.creditDisplayName(name: "Иван Иванов", originalName: nil) == "Иван Иванов")
    #expect(LiveTMDBService.creditDisplayName(name: nil, originalName: "Ivan Ivanov") == "Ivan Ivanov")
    #expect(LiveTMDBService.creditDisplayName(name: "  ", originalName: "  ") == nil)
}

@Test func tmdbClassificationFallsBackToUS() throws {
    let data = Data("""
    {
      "release_dates": {
        "results": [
          { "iso_3166_1": "FR", "release_dates": [{ "certification": "", "type": 3 }] },
          { "iso_3166_1": "US", "release_dates": [{ "certification": "R", "type": 3 }] }
        ]
      }
    }
    """.utf8)
    let detail = try JSONDecoder().decode(LiveTMDBService.MovieDetail.self, from: data)
    let service = LiveTMDBService(tokenProvider: { nil }, cacheDirectory: nil)
    var display = TMDBDisplay()
    service.applyMovieCredits(from: detail, to: &display)
    #expect(display.officialRating == "R")
}

@Test func tmdbRecommendationRequiresIMDbIdentifier() {
    let recommendation = TMDBRecommendation(
        id: "tmdb:101",
        tmdbID: 101,
        type: "movie",
        title: "Recommendation"
    )
    let resolved = LiveTMDBService.resolvedRecommendation(recommendation, imdbID: "tt0101010")
    #expect(resolved?.id == "tt0101010")
    #expect(resolved?.tmdbID == 101)
    #expect(LiveTMDBService.resolvedRecommendation(recommendation, imdbID: nil) == nil)
    #expect(LiveTMDBService.resolvedRecommendation(recommendation, imdbID: "tmdb:101") == nil)
}

@Test func tmdbCreditsSurviveDisplayCacheRoundTrip() throws {
    let detail = try JSONDecoder().decode(
        LiveTMDBService.MovieDetail.self,
        from: try creditsFixture("movie_credits")
    )
    let service = LiveTMDBService(tokenProvider: { nil }, cacheDirectory: nil)
    var display = TMDBDisplay(title: "Film français")
    service.applyMovieCredits(from: detail, to: &display)
    let encoded = try JSONEncoder().encode(display)
    let decoded = try JSONDecoder().decode(TMDBDisplay.self, from: encoded)
    #expect(decoded == display)
}

@Test func tmdbRecommendationsWithoutTokenAreEmpty() async {
    let service = LiveTMDBService(tokenProvider: { nil }, cacheDirectory: nil)
    let recommendations = await service.recommendations(stremioID: "tmdb:550", type: "movie")
    #expect(recommendations.isEmpty)
}
