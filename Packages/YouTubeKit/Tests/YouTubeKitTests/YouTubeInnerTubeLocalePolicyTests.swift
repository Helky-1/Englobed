import Testing
@testable import YouTubeKit

@Test func localePolicyUsesFrenchLanguageAndRegion() {
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "fr-FR",
        deviceRegion: nil
    ) == YouTubeInnerTubeLocale(hl: "fr", gl: "FR"))
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "fr-CA",
        deviceRegion: nil
    ) == YouTubeInnerTubeLocale(hl: "fr", gl: "CA"))
}

@Test func localePolicyPrefersDeviceRegionOverLanguageRegion() {
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "fr-CA",
        deviceRegion: "US"
    ) == YouTubeInnerTubeLocale(hl: "fr", gl: "US"))
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "en-GB",
        deviceRegion: nil
    ) == YouTubeInnerTubeLocale(hl: "en", gl: "GB"))
}

@Test func localePolicyHandlesLanguageOnlyAndUnknownRegion() {
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "fr",
        deviceRegion: "CA"
    ) == YouTubeInnerTubeLocale(hl: "fr", gl: "CA"))
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "fr",
        deviceRegion: "ZZ"
    ) == YouTubeInnerTubeLocale(hl: "fr", gl: "US"))
}

@Test func localePolicyFallsBackFromInvalidValues() {
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "not a locale",
        deviceRegion: "ZZ"
    ) == YouTubeInnerTubeLocale.localFallback)
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "fr_FR",
        deviceRegion: "ZZ",
        systemLanguage: "de-DE"
    ) == YouTubeInnerTubeLocale(hl: "de", gl: "DE"))
}

@Test func localePolicyPreservesBCP47Script() {
    #expect(YouTubeInnerTubeLocalePolicy.make(
        appLanguage: "zh-Hans",
        deviceRegion: "TW"
    ) == YouTubeInnerTubeLocale(hl: "zh-Hans", gl: "TW"))
}
