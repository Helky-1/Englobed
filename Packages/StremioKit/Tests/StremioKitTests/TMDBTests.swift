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

@Test func tmdbPreferredSeasonPosterSkipsSeriesDuplicate() {
    let series = URL(string: "https://image.tmdb.org/t/p/w500/series.jpg")!
    let path = LiveTMDBService.preferredSeasonPosterPath(
        from: [
            (path: "/series.jpg", language: "fr", vote: 9),
            (path: "/season-s1.jpg", language: "en", vote: 5),
        ],
        excluding: series
    )
    #expect(path == "/season-s1.jpg")
}

@Test func tmdbPreferredSeasonPosterFallsBackWhenOnlySeriesDuplicate() {
    // Pas d’alternative distincte → garder l’art officiel (évite poster saison vide).
    let series = URL(string: "https://image.tmdb.org/t/p/w500/series.jpg")!
    let path = LiveTMDBService.preferredSeasonPosterPath(
        from: [
            (path: "/series.jpg", language: "en", vote: 8),
        ],
        excluding: series
    )
    #expect(path == "/series.jpg")
}

@Test func tmdbRemovingSeriesDuplicatePostersDropsGlobalArt() {
    let series = URL(string: "https://image.tmdb.org/t/p/w500/5Xc7WpWsgflfgEMoBlf9TmWhfbH.jpg")!
    let map: [Int: URL] = [
        1: URL(string: "https://image.tmdb.org/t/p/w500/abeH7n5pcuQcwYcTxG6DTZvXLP1.jpg")!,
        2: series,
        3: URL(string: "https://image.tmdb.org/t/p/original/5Xc7WpWsgflfgEMoBlf9TmWhfbH.jpg")!,
    ]
    let cleaned = LiveTMDBService.removingSeriesDuplicatePosters(map, seriesPoster: series)
    #expect(cleaned.count == 1)
    #expect(cleaned[1]?.lastPathComponent == "abeH7n5pcuQcwYcTxG6DTZvXLP1.jpg")
    #expect(cleaned[2] == nil)
    #expect(cleaned[3] == nil)
    #expect(LiveTMDBService.isSamePoster(series, map[3]) == true)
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

@Test func tmdbMissingSeasonNumbersSkipsAlreadyResolved() {
    // Saisons déjà passées par `/images` (resolved) ne sont pas re-fetchées.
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

@Test func tmdbSeasonImagesQueryOmitsLanguage() {
    // Doc `/tv/.../season/.../images` : `language` filtre → ne pas l’envoyer (toutes les images).
    let q = LiveTMDBService.seasonImagesQuery
    #expect(q.isEmpty)
    #expect(q["language"] == nil)
    #expect(q["include_image_language"] == nil)
}

@Test func tmdbSeriesImageQueryHasNoLanguageFilter() {
    // Série/film : include_image_language seul (pas de `language` qui restreint).
    let q = LiveTMDBService.seriesImageQuery
    #expect(q["language"] == nil)
    #expect(q["include_image_language"] == "fr,en,null")
}

@Test func tmdbSeasonPosterMapMobLand247718() {
    // Fixture site TMDB `/tv/247718` MobLand — S1/S2 poster_path distincts de l’affiche série.
    // CDN vérifié 200 (2026-11-22) : image.tmdb.org/t/p/w500{path}
    let seriesPoster = "/5Xc7WpWsgflfgEMoBlf9TmWhfbH.jpg"
    let map = LiveTMDBService.seasonPosterMap(paths: [
        (season: 1, posterPath: "/abeH7n5pcuQcwYcTxG6DTZvXLP1.jpg"),
        (season: 2, posterPath: "/fTlH5NNTXOP96mElp0DaIStRVvK.jpg"),
        (season: 3, posterPath: nil), // annoncée, 0 épisode
    ])
    #expect(map.count == 2)
    #expect(map[1]?.absoluteString == "https://image.tmdb.org/t/p/w500/abeH7n5pcuQcwYcTxG6DTZvXLP1.jpg")
    #expect(map[2]?.absoluteString == "https://image.tmdb.org/t/p/w500/fTlH5NNTXOP96mElp0DaIStRVvK.jpg")
    #expect(map[3] == nil)
    #expect(map[1]?.absoluteString != map[2]?.absoluteString)
    #expect(map[1]?.lastPathComponent != "5Xc7WpWsgflfgEMoBlf9TmWhfbH.jpg")
    #expect(map[2]?.lastPathComponent != "5Xc7WpWsgflfgEMoBlf9TmWhfbH.jpg")
    #expect(seriesPoster.hasSuffix("5Xc7WpWsgflfgEMoBlf9TmWhfbH.jpg"))
}

@Test func tmdbPreferredSeasonPosterMobLandEnglishOnly() {
    // MobLand S1/S2 : posters catalogue quasi tous `en` (pas de fr sur la page images).
    // Sans `include_image_language=en,null`, un filtre fr-FR seul → posters[].
    let path = LiveTMDBService.preferredSeasonPosterPath(from: [
        (path: "/abeH7n5pcuQcwYcTxG6DTZvXLP1.jpg", language: "en", vote: 5.8),
        (path: "/other-en.jpg", language: "en", vote: 5.1),
    ])
    #expect(path == "/abeH7n5pcuQcwYcTxG6DTZvXLP1.jpg")
}

@Test func tmdbMobLandAllSeasonsNeedImagesUntilResolved() {
    // Première visite : resolved vide → S1/S2/S3 partent toutes sur `/season/{n}/images` (sans language).
    let first = LiveTMDBService.missingSeasonNumbers(
        seasonNumbers: [1, 2, 3],
        present: []
    )
    #expect(first == [1, 2, 3])
    // Après résolution S1/S2 : seul S3 (ou toute nouvelle) reste à fetcher.
    let next = LiveTMDBService.missingSeasonNumbers(
        seasonNumbers: [1, 2, 3],
        present: [1, 2]
    )
    #expect(next == [3])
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
