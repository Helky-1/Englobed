import Testing
@testable import EnglobeDCore

@Test func strongAnimeIDsAreCanonicalAndCaseInsensitive() {
    for id in ["AniList:123", "kitsu:abc", "MAL:456", "myanimelist:456", "anidb:789", "anisearch:111", "anime-planet:222"] {
        #expect(AnimeClassificationPolicy.classify(AnimeMetadata(ids: [id])) == .anime)
    }
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(providerIDs: ["AniList": "123"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(providerIDs: ["Kitsu": "abc"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(providerIDs: ["MAL": "456"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(providerIDs: ["AniDB": "789"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(providerIDs: ["Anime-Planet": "222"])
    ) == .anime)
}

@Test func emptyProviderValuesAndBarePrefixesAreNotAnimeEvidence() {
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(ids: ["anilist:"], providerIDs: ["Kitsu": " "], mediaType: "Movie")
    ) == .notAnime)
}

@Test func canonicalAnimeLabelsAndStremioTypeArePositive() {
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(genres: ["Animé", "Drama"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(tags: [" Anime "])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(mediaType: "Anime")
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(genres: ["Japanese Animation"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(tags: ["anime series"])
    ) == .anime)
}

@Test func animationNeedsJapaneseOriginOrLanguage() {
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(genres: ["Animation"], originCountry: "JP")
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(genres: ["Animation"], originalLanguage: "ja")
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(genres: ["Animation"], originCountry: "US", originalLanguage: "en")
    ) == .unknown)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(genres: ["Animation"])
    ).isAnime == false)
}

@Test func recognizedAnimeStudioIsPositive() {
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(studios: ["Studio Ghibli"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(studios: ["Toei Animation"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(studios: ["Madhouse"])
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(studios: ["Wit Studio"], mediaType: "Movie")
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(studios: ["Ufotable"], genres: ["Action"])
    ) == .anime)
}

@Test func titleKeywordsWithJapaneseOriginArePositive() {
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(name: "My Anime Title", originCountry: "JP")
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(name: "Shonen Hero", originalLanguage: "ja")
    ) == .anime)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(name: "Isekai Adventures", genres: ["Animation"])
    ) == .anime)
}

@Test func titleKeywordsAloneAreNotEnough() {
    // Sans origine japonaise ni label animation, un mot-clé seul ne suffit pas.
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(name: "My Anime Title", originCountry: "US", originalLanguage: "en", mediaType: "Movie")
    ) == .notAnime)
}

@Test func missingMetadataIsUnknownAndOtherMetadataIsNotAnime() {
    #expect(AnimeClassificationPolicy.classify(AnimeMetadata()) == .unknown)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(ids: ["tt123"], genres: ["Drama"], mediaType: "Movie")
    ) == .notAnime)
}

@Test func manualOverrideWinsOverMetadata() {
    let animeID = AnimeMetadata(ids: ["anilist:123"], manualOverride: false)
    let animation = AnimeMetadata(genres: ["Animation"], manualOverride: true)
    let studio = AnimeMetadata(studios: ["Studio Ghibli"], manualOverride: false)
    #expect(AnimeClassificationPolicy.classify(animeID) == .notAnime)
    #expect(AnimeClassificationPolicy.classify(animation) == .anime)
    #expect(AnimeClassificationPolicy.classify(studio) == .notAnime)
}

@Test func manualOverrideKeysAreStable() {
    #expect(AnimeClassificationPolicy.overrideKey(for: " AniList:123 ") == "anime.override.anilist:123")
    #expect(AnimeClassificationPolicy.overrideKey(for: " ") == nil)
    #expect(AnimeClassificationPolicy.overrideValue("1") == true)
    #expect(AnimeClassificationPolicy.overrideValue("0") == false)
    #expect(AnimeClassificationPolicy.overrideValue("yes") == nil)
}
