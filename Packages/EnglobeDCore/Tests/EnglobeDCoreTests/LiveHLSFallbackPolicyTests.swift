import Testing
@testable import EnglobeDCore

@Test func liveHLSBypassRemainsTheDefault() {
    #expect(LiveHLSFallbackPolicy.shouldUseNativeRemoteHLS(
        isLive: true, fallbackAlreadyActive: false, ingestOptIn: false
    ))
    #expect(!LiveHLSFallbackPolicy.shouldUseNativeRemoteHLS(
        isLive: true, fallbackAlreadyActive: false, ingestOptIn: true
    ))
    #expect(LiveHLSFallbackPolicy.shouldUseNativeRemoteHLS(
        isLive: true, fallbackAlreadyActive: true, ingestOptIn: true
    ))
    #expect(LiveHLSFallbackPolicy.shouldUseNativeRemoteHLS(
        isLive: false, fallbackAlreadyActive: false, ingestOptIn: true
    ))
}

@Test func liveHLSFallbackRequiresOptInAndCompatibilityFailure() {
    #expect(LiveHLSFallbackPolicy.shouldFallback(
        isLive: true, ingestOptIn: true, fallbackAlreadyActive: false,
        nativeRemoteHLS: false, compatibilityFailure: true
    ))
    #expect(!LiveHLSFallbackPolicy.shouldFallback(
        isLive: true, ingestOptIn: true, fallbackAlreadyActive: false,
        nativeRemoteHLS: false, compatibilityFailure: false
    ))
    #expect(!LiveHLSFallbackPolicy.shouldFallback(
        isLive: true, ingestOptIn: false, fallbackAlreadyActive: false,
        nativeRemoteHLS: false, compatibilityFailure: true
    ))
}

@Test func liveHLSFallbackIsSingleShotAndLiveOnly() {
    #expect(!LiveHLSFallbackPolicy.shouldFallback(
        isLive: true, ingestOptIn: true, fallbackAlreadyActive: true,
        nativeRemoteHLS: false, compatibilityFailure: true
    ))
    #expect(!LiveHLSFallbackPolicy.shouldFallback(
        isLive: true, ingestOptIn: true, fallbackAlreadyActive: false,
        nativeRemoteHLS: true, compatibilityFailure: true
    ))
    #expect(!LiveHLSFallbackPolicy.shouldFallback(
        isLive: false, ingestOptIn: true, fallbackAlreadyActive: false,
        nativeRemoteHLS: false, compatibilityFailure: true
    ))
}
