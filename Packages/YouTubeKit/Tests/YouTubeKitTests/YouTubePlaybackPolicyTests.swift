import Testing
@testable import YouTubeKit

@Test func upNextListIsOnlyUsedForNonMusicYouTubePlayback() {
    #expect(YouTubePlaybackPolicy.usesUpNextList(isYouTubePlayback: true, isMusicPlayback: false))
    #expect(!YouTubePlaybackPolicy.usesUpNextList(isYouTubePlayback: true, isMusicPlayback: true))
    #expect(!YouTubePlaybackPolicy.usesUpNextList(isYouTubePlayback: false, isMusicPlayback: false))
}

@Test func autoplayUsesIndependentYouTubePreferenceOnlyForUpNextList() {
    #expect(YouTubePlaybackPolicy.autoplayEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        youTubeAutoplay: true,
        defaultAutoplay: false
    ))
    #expect(!YouTubePlaybackPolicy.autoplayEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        youTubeAutoplay: false,
        defaultAutoplay: true
    ))
    #expect(YouTubePlaybackPolicy.autoplayEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: true,
        youTubeAutoplay: false,
        defaultAutoplay: true
    ))
    #expect(!YouTubePlaybackPolicy.autoplayEnabled(
        isYouTubePlayback: false,
        isMusicPlayback: false,
        youTubeAutoplay: true,
        defaultAutoplay: false
    ))
}

@Test func upNextPromptIsIndependentOnlyForUpNextList() {
    #expect(YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        nextPrompt: "off"
    ))
    #expect(!YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: true,
        nextPrompt: "off"
    ))
    #expect(YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: false,
        isMusicPlayback: false,
        nextPrompt: "end"
    ))
    #expect(!YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: false,
        isMusicPlayback: false,
        nextPrompt: "off"
    ))
}
