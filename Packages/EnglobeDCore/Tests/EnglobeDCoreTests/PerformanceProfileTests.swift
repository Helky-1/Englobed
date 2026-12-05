import Foundation
import Testing
@testable import EnglobeDCore

@Test func performanceProfileDefaultMatchesCurrentBehavior() {
    let profile = PerformanceProfile.make(light: false, thermalSerious: false, reduceMotion: false)
    #expect(profile.washBlur)
    #expect(profile.heroAutoAdvance)
    #expect(profile.cardPreviews)
    #expect(profile.cardTrailers)
    #expect(profile.staggerMax == PerformanceProfile.currentStaggerMax)
    #expect(profile.crossfadeSeconds == PerformanceProfile.currentCrossfadeSeconds)
    #expect(profile.imageMaxPixel == PerformanceProfile.currentImageMaxPixel)
    #expect(profile.epgPrefetchConcurrency == PerformanceProfile.epgPrefetchUnbounded)
}

@Test func performanceProfileLightCutsCostWithoutExceedingDefaults() {
    let profile = PerformanceProfile.make(light: true, thermalSerious: false, reduceMotion: false)
    #expect(!profile.washBlur)
    #expect(!profile.heroAutoAdvance)
    #expect(!profile.cardPreviews)
    #expect(!profile.cardTrailers)
    #expect(profile.staggerMax == 0)
    #expect(profile.crossfadeSeconds <= PerformanceProfile.fastCrossfadeSeconds)
    #expect(profile.imageMaxPixel == PerformanceProfile.lightImageMaxPixel)
    #expect(profile.epgPrefetchConcurrency == PerformanceProfile.epgPrefetchLight)
    #expect(profile.epgPrefetchConcurrency < PerformanceProfile.epgPrefetchUnbounded)
    #expect(profile.imageMaxPixel < PerformanceProfile.currentImageMaxPixel)
}

@Test func performanceProfileThermalDisablesPreviewsOnly() {
    let profile = PerformanceProfile.make(light: false, thermalSerious: true, reduceMotion: false)
    #expect(profile.washBlur)
    #expect(profile.heroAutoAdvance)
    #expect(!profile.cardPreviews)
    #expect(!profile.cardTrailers)
    #expect(profile.staggerMax == PerformanceProfile.currentStaggerMax)
    #expect(profile.crossfadeSeconds == PerformanceProfile.currentCrossfadeSeconds)
    #expect(profile.imageMaxPixel == PerformanceProfile.currentImageMaxPixel)
    #expect(profile.epgPrefetchConcurrency == PerformanceProfile.epgPrefetchUnbounded)
}

@Test func performanceProfileReduceMotionDropsStaggerAndHero() {
    let profile = PerformanceProfile.make(light: false, thermalSerious: false, reduceMotion: true)
    #expect(profile.washBlur)
    #expect(!profile.heroAutoAdvance)
    #expect(profile.cardPreviews)
    #expect(profile.cardTrailers)
    #expect(profile.staggerMax == 0)
    #expect(profile.crossfadeSeconds <= PerformanceProfile.fastCrossfadeSeconds)
    #expect(profile.imageMaxPixel == PerformanceProfile.currentImageMaxPixel)
}

@Test func performanceProfileCombinationsNeverExceedTheCurrentProfile() {
    let current = PerformanceProfile.make(light: false, thermalSerious: false, reduceMotion: false)
    let cases: [PerformanceProfile] = [
        current,
        .make(light: true, thermalSerious: false, reduceMotion: false),
        .make(light: false, thermalSerious: true, reduceMotion: false),
        .make(light: false, thermalSerious: false, reduceMotion: true),
        .make(light: true, thermalSerious: true, reduceMotion: false),
        .make(light: true, thermalSerious: false, reduceMotion: true),
        .make(light: false, thermalSerious: true, reduceMotion: true),
        .make(light: true, thermalSerious: true, reduceMotion: true),
    ]
    for profile in cases {
        #expect(profile.staggerMax <= current.staggerMax)
        #expect(profile.crossfadeSeconds <= current.crossfadeSeconds)
        #expect(profile.imageMaxPixel <= current.imageMaxPixel)
        #expect(profile.epgPrefetchConcurrency <= current.epgPrefetchConcurrency)
    }
    let everything = PerformanceProfile.make(light: true, thermalSerious: true, reduceMotion: true)
    #expect(!everything.washBlur)
    #expect(!everything.heroAutoAdvance)
    #expect(!everything.cardPreviews)
    #expect(!everything.cardTrailers)
    #expect(everything.staggerMax == 0)
}
