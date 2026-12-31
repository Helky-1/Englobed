import Foundation
import Testing
@testable import EnglobeDCore

@Test func playButtonMovieNeverWatchedShowsRuntime() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: false,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: nil,
        runtimeMs: 128 * 60_000,
        playedPercentage: nil,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: nil
    )
    #expect(info.kind == .play)
    #expect(info.primary == .play)
    #expect(info.secondary == .runtime(minutes: 128))
    #expect(info.progress == nil)
    #expect(info.showsPlayButton)
}

@Test func playButtonMovieAtZeroSecondsIsPlayNotResume() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: false,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: 0,
        runtimeMs: 7_200_000,
        playedPercentage: 0,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: nil
    )
    #expect(info.kind == .play)
    #expect(info.primary == .play)
    #expect(info.progress == nil)
}

@Test func playButtonMovieInProgressHasBarAndTimeLeft() {
    let resume: Double = 72 * 60_000
    let runtime: Double = 128 * 60_000
    let info = PlayButtonInfoBuilder.make(
        isSeries: false,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: resume,
        runtimeMs: runtime,
        playedPercentage: resume / runtime * 100,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: nil
    )
    #expect(info.kind == .resume)
    #expect(info.primary == .resumeFrom(clock: "1:12:00"))
    #expect(info.secondary == .timeLeft(minutes: 56))
    #expect(info.progress != nil)
    #expect(abs((info.progress ?? 0) - resume / runtime) < 0.001)
}

@Test func playButtonMovieFinishedIsRewatch() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: false,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: 7_200_000,
        runtimeMs: 7_200_000,
        playedPercentage: 100,
        isFullyWatched: true,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: nil
    )
    #expect(info.kind == .rewatch)
    #expect(info.primary == .rewatch)
    #expect(info.secondary == .watched)
    #expect(info.progress == nil)
}

@Test func playButtonMovieAtThresholdTreatedAsFinished() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: false,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: 90 * 60_000,
        runtimeMs: 100 * 60_000,
        playedPercentage: 90,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: nil
    )
    #expect(info.kind == .rewatch)
    #expect(info.progress == nil)
}

@Test func playButtonMovieUnknownDurationHasNoTimeLeft() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: false,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: 600_000,
        runtimeMs: nil,
        playedPercentage: nil,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: nil
    )
    #expect(info.kind == .resume)
    #expect(info.secondary == nil)
    #expect(info.progress == nil)
}

@Test func playButtonSeriesNextUnstarted() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: true,
        episodeCode: "S01E05",
        episodeTitle: "Pilot suite",
        resumeMs: nil,
        runtimeMs: 42 * 60_000,
        playedPercentage: nil,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: "S01E01"
    )
    #expect(info.kind == .play)
    #expect(info.primary == .playEpisode(code: "S01E05"))
    #expect(info.secondary == .runtime(minutes: 42))
    #expect(info.progress == nil)
}

@Test func playButtonSeriesInProgress() {
    let resume: Double = 10 * 60_000
    let runtime: Double = 42 * 60_000
    let info = PlayButtonInfoBuilder.make(
        isSeries: true,
        episodeCode: "S01E04",
        episodeTitle: "The One",
        resumeMs: resume,
        runtimeMs: runtime,
        playedPercentage: resume / runtime * 100,
        isFullyWatched: false,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: "S01E01"
    )
    #expect(info.kind == .resume)
    #expect(info.primary == .resumeEpisode(code: "S01E04"))
    #expect(info.secondary == .timeLeft(minutes: 32))
    #expect(info.progress != nil)
}

@Test func playButtonSeriesFullyWatchedRewatchFromFirst() {
    let info = PlayButtonInfoBuilder.make(
        isSeries: true,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: nil,
        runtimeMs: nil,
        playedPercentage: nil,
        isFullyWatched: true,
        isReleased: true,
        upcomingCode: nil,
        upcomingAirDate: nil,
        firstRegularEpisodeCode: "S01E01"
    )
    #expect(info.kind == .rewatch)
    #expect(info.primary == .rewatchFrom(code: "S01E01"))
    #expect(info.secondary == .watched)
    #expect(info.showsPlayButton)
}

@Test func playButtonSeriesUpcomingNoButton() {
    let air = Date(timeIntervalSince1970: 1_700_000_000)
    let info = PlayButtonInfoBuilder.make(
        isSeries: true,
        episodeCode: nil,
        episodeTitle: nil,
        resumeMs: nil,
        runtimeMs: nil,
        playedPercentage: nil,
        isFullyWatched: false,
        isReleased: false,
        upcomingCode: "S02E03",
        upcomingAirDate: air,
        firstRegularEpisodeCode: "S01E01"
    )
    #expect(info.kind == .upcoming)
    #expect(!info.showsPlayButton)
    #expect(info.secondary == .upcoming(code: "S02E03", airDate: air))
}

@Test func playButtonAccessibilityPercentIsRoundedAndClamped() {
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(0.564) == "56 %")
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(0.556) == "56 %")
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(-0.1) == "0 %")
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(1.1) == "100 %")
}

@Test func playButtonAccessibilityPercentRejectsInvalidValues() {
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(nil) == nil)
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(Double.nan) == nil)
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(Double.infinity) == nil)
    #expect(PlayButtonInfoBuilder.accessibilityPercentText(-Double.infinity) == nil)
}

@Test func playButtonAccessibilityPercentIsIndependentFromRemainingTime() {
    let info = PlayButtonInfo(
        kind: .resume,
        primary: .resumeFrom(clock: "1:12:00"),
        secondary: .timeLeft(minutes: 56),
        progress: 72.0 / 128.0,
        showsPlayButton: true
    )

    #expect(PlayButtonInfoBuilder.accessibilityPercentText(info.progress) == "56 %")
    #expect(info.secondary == .timeLeft(minutes: 56))
}

@Test func playButtonAccessibilityLabelIncludesRemainingTimeOnce() {
    let base = "Resume, Example"
    let remaining = "56 min left"

    #expect(
        PlayButtonInfoBuilder.accessibilityLabel(base: base, remainingTime: remaining)
            == "Resume, Example, 56 min left"
    )
    #expect(
        PlayButtonInfoBuilder.accessibilityLabel(
            base: "Resume, Example, 56 min left",
            remainingTime: remaining
        ) == "Resume, Example, 56 min left"
    )
    #expect(PlayButtonInfoBuilder.accessibilityLabel(base: base, remainingTime: nil) == base)
    #expect(PlayButtonInfoBuilder.accessibilityLabel(base: base, remainingTime: "") == base)
}
