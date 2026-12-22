import Testing
@testable import EnglobeDCore

@Test func globalSettingControlsAnimeWithoutAnOverride() {
    #expect(AnimeUpscalingPolicy.isEnabled(
        globalSetting: true, manualOverride: nil, classification: .anime, eligible: true
    ))
    #expect(!AnimeUpscalingPolicy.isEnabled(
        globalSetting: false, manualOverride: nil, classification: .anime, eligible: true
    ))
}

@Test func manualOverrideWinsOverTheGlobalSetting() {
    #expect(AnimeUpscalingPolicy.isEnabled(
        globalSetting: false, manualOverride: true, classification: .anime, eligible: true
    ))
    #expect(!AnimeUpscalingPolicy.isEnabled(
        globalSetting: true, manualOverride: false, classification: .notAnime, eligible: true
    ))
}

@Test func nonAnimeAndUnknownClassificationsStayOff() {
    #expect(!AnimeUpscalingPolicy.isEnabled(
        globalSetting: true, manualOverride: nil, classification: .notAnime, eligible: true
    ))
    #expect(!AnimeUpscalingPolicy.isEnabled(
        globalSetting: true, manualOverride: nil, classification: .unknown, eligible: true
    ))
}

@Test func ineligibleTitlesNeverRequestUpscaling() {
    #expect(!AnimeUpscalingPolicy.isEnabled(
        globalSetting: true, manualOverride: true, classification: .anime, eligible: false
    ))
}
