import Testing
@testable import EnglobeDCore

@Test func liveWaitingFollowsPlaybackPhaseAndFirstFrame() {
    #expect(LivePlaybackPolicy.isWaiting(phase: .loading, hasFirstFrame: false))
    #expect(LivePlaybackPolicy.isWaiting(phase: .seeking, hasFirstFrame: true))
    #expect(LivePlaybackPolicy.isWaiting(phase: .rebuffering, hasFirstFrame: true))
    #expect(LivePlaybackPolicy.isWaiting(phase: .stalled(reconnecting: true), hasFirstFrame: true))
    #expect(LivePlaybackPolicy.isWaiting(phase: .playing, hasFirstFrame: false))
    #expect(!LivePlaybackPolicy.isWaiting(phase: .playing, hasFirstFrame: true))
    #expect(LivePlaybackPolicy.isWaiting(phase: .paused, hasFirstFrame: false))
    #expect(!LivePlaybackPolicy.isWaiting(phase: .paused, hasFirstFrame: true))
    #expect(!LivePlaybackPolicy.isWaiting(phase: .idle, hasFirstFrame: false))
    #expect(!LivePlaybackPolicy.isWaiting(phase: .ended, hasFirstFrame: true))
    #expect(!LivePlaybackPolicy.isWaiting(phase: .failed, hasFirstFrame: false))
}

@Test func liveWatchdogWaitsForEngineRetries() {
    #expect(LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .rebuffering, isChannel: true, isLive: true,
        hasEstablishedPlayback: true, hasFailure: false
    ))
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .stalled(reconnecting: true), isChannel: true, isLive: true,
        hasEstablishedPlayback: true, hasFailure: false
    ))
    #expect(LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .stalled(reconnecting: false), isChannel: true, isLive: true,
        hasEstablishedPlayback: true, hasFailure: false
    ))
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .seeking, isChannel: true, isLive: true,
        hasEstablishedPlayback: true, hasFailure: false
    ))
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .loading, isChannel: true, isLive: true,
        hasEstablishedPlayback: true, hasFailure: false
    ))
}

@Test func liveWatchdogRequiresAnEstablishedHealthyChannel() {
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .rebuffering, isChannel: false, isLive: true,
        hasEstablishedPlayback: true, hasFailure: false
    ))
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .rebuffering, isChannel: true, isLive: false,
        hasEstablishedPlayback: true, hasFailure: false
    ))
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .rebuffering, isChannel: true, isLive: true,
        hasEstablishedPlayback: false, hasFailure: false
    ))
    #expect(!LivePlaybackPolicy.shouldArmStallWatchdog(
        phase: .rebuffering, isChannel: true, isLive: true,
        hasEstablishedPlayback: true, hasFailure: true
    ))
}

@Test func livePlaybackLimitsMatchEngineRecoveryBudget() {
    #expect(LivePlaybackPolicy.rebufferResumeSeconds == 2)
    #expect(LivePlaybackPolicy.stallWatchdogSeconds == 30)
}
