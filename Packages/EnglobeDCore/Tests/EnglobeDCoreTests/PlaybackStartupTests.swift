import Testing
@testable import EnglobeDCore

@Test func startupTimeoutOnlyWhenWaiting() {
    #expect(
        PlaybackStartup.didTimeOut(loadBeganAt: 0, now: 20, hasStarted: false, hasFailure: false)
    )
    #expect(
        !PlaybackStartup.didTimeOut(loadBeganAt: 0, now: 19, hasStarted: false, hasFailure: false)
    )
    #expect(
        !PlaybackStartup.didTimeOut(loadBeganAt: 0, now: 30, hasStarted: true, hasFailure: false)
    )
    #expect(
        !PlaybackStartup.didTimeOut(loadBeganAt: 0, now: 30, hasStarted: false, hasFailure: true)
    )
    #expect(PlaybackStartup.formatProbeSeconds == 8)
    #expect(PlaybackStartup.formatProbeSeconds < PlaybackStartup.timeoutSeconds)
    #expect(
        PlaybackStartup.didTimeOut(
            loadBeganAt: 0, now: 8, hasStarted: false, hasFailure: false,
            timeout: PlaybackStartup.formatProbeSeconds
        )
    )
    #expect(
        !PlaybackStartup.didTimeOut(
            loadBeganAt: 0, now: 8, hasStarted: false, hasFailure: false
        )
    )
}
