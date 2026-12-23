import Testing
@testable import YouTubeKit

@Test func musicPreferencesGateLyricsAndBackgroundAudio() {
    for enabled in [false, true] {
        #expect(YouTubeMusicPlaybackPolicy.shouldFetchLyrics(
            isMusicPlayback: true,
            isEnabled: enabled
        ) == enabled)
        #expect(YouTubeMusicPlaybackPolicy.backgroundAudioEnabled(
            isMusicPlayback: true,
            isEnabled: enabled
        ) == enabled)
        #expect(!YouTubeMusicPlaybackPolicy.shouldFetchLyrics(
            isMusicPlayback: false,
            isEnabled: enabled
        ))
        #expect(!YouTubeMusicPlaybackPolicy.backgroundAudioEnabled(
            isMusicPlayback: false,
            isEnabled: enabled
        ))
    }
}
