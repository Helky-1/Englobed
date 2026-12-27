import Foundation
import Testing
@testable import YouTubeKit

@Test func upNextListIsOnlyUsedForNonMusicYouTubePlayback() {
    #expect(YouTubePlaybackPolicy.usesUpNextList(isYouTubePlayback: true, isMusicPlayback: false))
    #expect(!YouTubePlaybackPolicy.usesUpNextList(isYouTubePlayback: true, isMusicPlayback: true))
    #expect(!YouTubePlaybackPolicy.usesUpNextList(isYouTubePlayback: false, isMusicPlayback: false))
}

@Test func roadmapUpNextExcludesLiveMusicLegacyAndOtherPlayback() {
    #expect(YouTubePlaybackPolicy.usesRoadmapUpNext(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        isLive: false,
        legacyPlayer: false
    ))
    #expect(!YouTubePlaybackPolicy.usesRoadmapUpNext(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        isLive: true,
        legacyPlayer: false
    ))
    #expect(!YouTubePlaybackPolicy.usesRoadmapUpNext(
        isYouTubePlayback: true,
        isMusicPlayback: true,
        isLive: false,
        legacyPlayer: false
    ))
    #expect(!YouTubePlaybackPolicy.usesRoadmapUpNext(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        isLive: false,
        legacyPlayer: true
    ))
    #expect(!YouTubePlaybackPolicy.usesRoadmapUpNext(
        isYouTubePlayback: false,
        isMusicPlayback: false,
        isLive: false,
        legacyPlayer: false
    ))
}

@Test func youTubeFinishWaitsForCountdownBeforePlayingNext() {
    #expect(YouTubePlaybackPolicy.finishAction(
        autoplayEnabled: true,
        hasNext: true,
        countdownRunning: true,
        cancelled: false
    ) == .waitForCountdown)
    #expect(YouTubePlaybackPolicy.finishAction(
        autoplayEnabled: true,
        hasNext: true,
        countdownRunning: false,
        cancelled: false
    ) == .playNext)
}

@Test func youTubeFinishCancellationPreventsAutoplay() {
    #expect(YouTubePlaybackPolicy.finishAction(
        autoplayEnabled: true,
        hasNext: true,
        countdownRunning: false,
        cancelled: true
    ) == .stay)
    #expect(YouTubePlaybackPolicy.finishAction(
        autoplayEnabled: false,
        hasNext: true,
        countdownRunning: false,
        cancelled: true
    ) == .close)
    #expect(YouTubePlaybackPolicy.finishAction(
        autoplayEnabled: true,
        hasNext: false,
        countdownRunning: false,
        cancelled: false
    ) == .close)
}

@Test func autoplayPreferencesAreIndependentAcrossAllDomainCombinations() {
    for stremio in [false, true] {
        for youTube in [false, true] {
            for music in [false, true] {
                #expect(YouTubePlaybackPolicy.autoplayEnabled(
                    isYouTubePlayback: false,
                    isMusicPlayback: false,
                    youTubeAutoplay: youTube,
                    musicAutoplay: music,
                    defaultAutoplay: stremio
                ) == stremio)
                #expect(YouTubePlaybackPolicy.autoplayEnabled(
                    isYouTubePlayback: true,
                    isMusicPlayback: false,
                    youTubeAutoplay: youTube,
                    musicAutoplay: music,
                    defaultAutoplay: stremio
                ) == youTube)
                #expect(YouTubePlaybackPolicy.autoplayEnabled(
                    isYouTubePlayback: true,
                    isMusicPlayback: true,
                    youTubeAutoplay: youTube,
                    musicAutoplay: music,
                    defaultAutoplay: stremio
                ) == music)
            }
        }
    }
}

@Test func upNextPromptDoesNotLeakStremioIntoMusic() {
    #expect(YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: false,
        nextPrompt: "off",
        musicAutoplay: false
    ))
    #expect(!YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: true,
        nextPrompt: "off",
        musicAutoplay: false
    ))
    #expect(YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: true,
        nextPrompt: "off",
        musicAutoplay: true
    ))
    #expect(!YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: true,
        isMusicPlayback: true,
        nextPrompt: "end",
        musicAutoplay: false
    ))
    #expect(YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: false,
        isMusicPlayback: false,
        nextPrompt: "end",
        musicAutoplay: false
    ))
    #expect(!YouTubePlaybackPolicy.promptEnabled(
        isYouTubePlayback: false,
        isMusicPlayback: false,
        nextPrompt: "off",
        musicAutoplay: true
    ))
}

@Test func storedItagsMapToMaximumHeights() {
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 137) == 1080)
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 136) == 720)
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 135) == 480)
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 134) == 360)
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 133) == 240)
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 160) == 144)
    #expect(YouTubePlaybackPolicy.maximumHeight(forItag: 18) == nil)
}

@Test func visibleQualitiesDeduplicateByHeightAndExclude4K() throws {
    let url = try #require(URL(string: "https://media.example/master.m3u8"))
    let options = [
        YouTubeQualityOption(id: "720-low", url: url, kind: .hls, height: 720, bitrate: 1_000),
        YouTubeQualityOption(id: "1080", url: url, kind: .hls, height: 1080, bitrate: 2_000),
        YouTubeQualityOption(id: "2160", url: url, kind: .hls, height: 2160, bitrate: 8_000),
        YouTubeQualityOption(id: "720-high", url: url, kind: .hls, height: 720, bitrate: 3_000),
    ]

    let visible = YouTubePlaybackPolicy.visibleQualityOptions(in: options)

    #expect(visible.map(\.id) == ["1080", "720-high"])
}

@Test func qualitySelectionNeverExceedsRequestedHeight() throws {
    let url = try #require(URL(string: "https://media.example/master.m3u8"))
    let options = [
        YouTubeQualityOption(id: "360", url: url, kind: .hls, height: 360, bitrate: 500),
        YouTubeQualityOption(id: "720-low", url: url, kind: .hls, height: 720, bitrate: 1_000),
        YouTubeQualityOption(id: "720-high", url: url, kind: .hls, height: 720, bitrate: 3_000),
        YouTubeQualityOption(id: "1080", url: url, kind: .hls, height: 1080, bitrate: 4_000),
    ]

    let selected = YouTubePlaybackPolicy.qualityOption(in: options, maximumHeight: 720)

    #expect(selected?.id == "720-high")
    #expect(YouTubePlaybackPolicy.qualityOption(in: options, maximumHeight: 144) == nil)
}

@Test func clientFailoverExcludesOnlyRefusedProfiles() {
    let clients = YouTubeClientProfile.defaultClients
    let remaining = YouTubePlaybackPolicy.clients(clients, excluding: ["VISIONOS"])
    #expect(remaining.map(\.name) == ["ANDROID", "ANDROID_VR", "IOS"])
    #expect(YouTubePlaybackPolicy.clients(clients, excluding: clients.map(\.name)).isEmpty)
}

@Test func failoverExclusionsDistinguishAutomaticAndManualRetry() {
    let failed = ["VISIONOS", "ANDROID", "ANDROID_VR"]
    #expect(YouTubePlaybackPolicy.failoverExclusions(
        failedClientNames: failed,
        currentClientName: "ANDROID_VR",
        clientCount: 3,
        isAutomatic: true
    ) == failed)
    #expect(YouTubePlaybackPolicy.failoverExclusions(
        failedClientNames: failed,
        currentClientName: "ANDROID_VR",
        clientCount: 3,
        isAutomatic: false
    ) == ["ANDROID_VR"])
    #expect(YouTubePlaybackPolicy.failoverExclusions(
        failedClientNames: ["VISIONOS"],
        currentClientName: "ANDROID",
        clientCount: 3,
        isAutomatic: false
    ) == ["VISIONOS", "ANDROID"])
}
