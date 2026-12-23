import Testing
@testable import YouTubeKit

@Test func audioSelectionRequiresACommittedCompatibleRoute() {
    #expect(YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: true,
        isLive: false,
        isCommitted: true,
        isRemoteBypass: false,
        canSeek: true
    ))
    #expect(!YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: false,
        isLive: false,
        isCommitted: true,
        isRemoteBypass: false,
        canSeek: true
    ))
    #expect(!YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: true,
        isLive: false,
        isCommitted: false,
        isRemoteBypass: false,
        canSeek: true
    ))
    #expect(!YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: true,
        isLive: false,
        isCommitted: true,
        isRemoteBypass: true,
        canSeek: true
    ))
}

@Test func audioSelectionRejectsSequentialVODButAllowsLiveRebuild() {
    #expect(!YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: true,
        isLive: false,
        isCommitted: true,
        isRemoteBypass: false,
        canSeek: false
    ))
    #expect(YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: true,
        isLive: true,
        isCommitted: true,
        isRemoteBypass: false,
        canSeek: false
    ))
    #expect(!YouTubeAudioSelectionPolicy.isAvailable(
        isAdvancedPlayback: true,
        isLive: true,
        isCommitted: true,
        isRemoteBypass: true,
        canSeek: false
    ))
}
