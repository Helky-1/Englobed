import Testing
@testable import EnglobeDCore

@Test func strongAnimeIDsAreCanonicalAndCaseInsensitive() {
    for id in ["AniList:123", "kitsu:abc", "MAL:456", "myanimelist:456", "anidb:789"] {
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

@Test func missingMetadataIsUnknownAndOtherMetadataIsNotAnime() {
    #expect(AnimeClassificationPolicy.classify(AnimeMetadata()) == .unknown)
    #expect(AnimeClassificationPolicy.classify(
        AnimeMetadata(ids: ["tt123"], genres: ["Drama"], mediaType: "Movie")
    ) == .notAnime)
}

@Test func manualOverrideWinsOverMetadata() {
    let animeID = AnimeMetadata(ids: ["anilist:123"], manualOverride: false)
    let animation = AnimeMetadata(genres: ["Animation"], manualOverride: true)
    #expect(AnimeClassificationPolicy.classify(animeID) == .notAnime)
    #expect(AnimeClassificationPolicy.classify(animation) == .anime)
}

@Test func manualOverrideKeysAreStable() {
    #expect(AnimeClassificationPolicy.overrideKey(for: " AniList:123 ") == "anime.override.anilist:123")
    #expect(AnimeClassificationPolicy.overrideKey(for: " ") == nil)
    #expect(AnimeClassificationPolicy.overrideValue("1") == true)
    #expect(AnimeClassificationPolicy.overrideValue("0") == false)
    #expect(AnimeClassificationPolicy.overrideValue("yes") == nil)
}
