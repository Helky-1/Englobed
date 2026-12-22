import Testing
@testable import EnglobeDCore

private let enabledVODPreferences = VODPlaybackPreferences(
    sharesSourceBytes: true,
    sourceByteStoreMemoryBytes: 1,
    boundsResumedHeadFetch: true,
    vodStartsPromptly: true,
    sourceTailPrefetchBytes: 1,
    vodSegmentDuration: 0.5
)

@Test func vodDefaultsPreserveEngineBehavior() {
    let resolved = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: 120,
        preferences: VODPlaybackPreferences()
    )
    #expect(resolved == VODPlaybackOptions())
}

@Test func liveAndNativeRemoteHLSDisableEveryVODOption() {
    for (isLive, nativeRemoteHLS) in [(true, false), (false, true), (true, true)] {
        let resolved = VODPlaybackPolicy.resolve(
            isLive: isLive,
            nativeRemoteHLS: nativeRemoteHLS,
            startPositionSeconds: 120,
            preferences: enabledVODPreferences
        )
        #expect(resolved == VODPlaybackOptions())
    }
}

@Test func resumedHeadBoundRequiresAPositiveFiniteStart() {
    var preferences = VODPlaybackPreferences()
    preferences.boundsResumedHeadFetch = true
    let invalidStarts: [Double?] = [nil, 0, -1, .nan, .infinity]
    for start in invalidStarts {
        let resolved = VODPlaybackPolicy.resolve(
            isLive: false,
            nativeRemoteHLS: false,
            startPositionSeconds: start,
            preferences: preferences
        )
        #expect(!resolved.boundsResumedHeadFetch)
    }
    let resumed = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: 0.1,
        preferences: preferences
    )
    #expect(resumed.boundsResumedHeadFetch)
}

@Test func byteStoreAndTailValuesAreBounded() {
    let resolved = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: enabledVODPreferences
    )
    #expect(resolved.sharesSourceBytes)
    #expect(resolved.sourceByteStoreMemoryBytes == 4 * 1024 * 1024)
    #expect(resolved.sourceTailPrefetchBytes == 64 * 1024)

    var large = enabledVODPreferences
    large.sourceTailPrefetchBytes = 8 * 1024 * 1024
    let clamped = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: large
    )
    #expect(clamped.sourceTailPrefetchBytes == 4 * 1024 * 1024)
}

@Test func memoryBudgetIsIgnoredWithoutSharing() {
    var preferences = VODPlaybackPreferences()
    preferences.sourceByteStoreMemoryBytes = 8 * 1024 * 1024
    let resolved = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: preferences
    )
    #expect(!resolved.sharesSourceBytes)
    #expect(resolved.sourceByteStoreMemoryBytes == nil)
}

@Test func segmentDurationIsBoundedAndNonFiniteValuesAreIgnored() {
    let low = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: enabledVODPreferences
    )
    #expect(low.vodSegmentDuration == 1)

    var high = enabledVODPreferences
    high.vodSegmentDuration = 8
    let highResult = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: high
    )
    #expect(highResult.vodSegmentDuration == 4)

    high.vodSegmentDuration = .nan
    let invalid = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: high
    )
    #expect(invalid.vodSegmentDuration == nil)
}

@Test func promptStartIsOnlyResolvedForNativeVOD() {
    let resolved = VODPlaybackPolicy.resolve(
        isLive: false,
        nativeRemoteHLS: false,
        startPositionSeconds: nil,
        preferences: enabledVODPreferences
    )
    #expect(resolved.vodStartsPromptly)
}
