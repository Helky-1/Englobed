import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func singleSessionOwnerReusesMusicAndStopsForAnotherSource() {
    let requestID = UUID()
    let otherRequestID = UUID()

    #expect(YouTubeMusicPlaybackSessionPolicy.presentation(
        requestIsMusic: true,
        requestID: requestID,
        activeRequestID: nil
    ) == .startNewSession)
    #expect(YouTubeMusicPlaybackSessionPolicy.presentation(
        requestIsMusic: true,
        requestID: requestID,
        activeRequestID: requestID
    ) == .reuseActiveSession)
    #expect(YouTubeMusicPlaybackSessionPolicy.presentation(
        requestIsMusic: true,
        requestID: otherRequestID,
        activeRequestID: requestID
    ) == .startNewSession)
    #expect(YouTubeMusicPlaybackSessionPolicy.presentation(
        requestIsMusic: false,
        requestID: otherRequestID,
        activeRequestID: requestID
    ) == .stopActiveSession)
}

@Test func miniPlayerAndFullScreenReuseIdentityWithoutReloadingPlayback() {
    let requestID = UUID()
    var generation = YouTubeMusicQueueGeneration()
    let staleToken = generation.next()
    let currentToken = generation.next()
    let transition = YouTubeMusicPlaybackSessionPolicy.presentation(
        requestIsMusic: true,
        requestID: requestID,
        activeRequestID: requestID
    )

    #expect(transition == .reuseActiveSession)
    #expect(!transition.requiresPlaybackLoad)
    #expect(!YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: requestID,
        activeRequestID: requestID,
        token: staleToken,
        generation: generation,
        isCancelled: false
    ))
    #expect(YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: requestID,
        activeRequestID: requestID,
        token: currentToken,
        generation: generation,
        isCancelled: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: requestID,
        activeRequestID: requestID,
        token: currentToken,
        generation: generation,
        isCancelled: true
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: UUID(),
        activeRequestID: requestID,
        token: currentToken,
        generation: generation,
        isCancelled: false
    ))
}

@Test func queueEditsUpdateOnlyTheMatchingActiveSession() {
    let currentQueueEntryID = makeLocalSong(1).queueEntryID
    let matching = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1),
        upNext: [makeLocalSong(3), makeLocalSong(2)],
        history: [makeLocalSong(0)]
    )
    let mismatched = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(2),
        upNext: matching.upNext,
        history: matching.history
    )

    #expect(YouTubeMusicPlaybackSessionPolicy.queueUpdate(
        currentQueueEntryID: currentQueueEntryID,
        queue: matching
    ) == .updateActiveQueue)
    #expect(YouTubeMusicPlaybackSessionPolicy.queueUpdate(
        currentQueueEntryID: currentQueueEntryID,
        queue: mismatched
    ) == .ignoreMismatchedSession)
    #expect(YouTubeMusicPlaybackSessionPolicy.queueUpdate(
        currentQueueEntryID: currentQueueEntryID,
        queue: YouTubeMusicQueueSnapshot(upNext: matching.upNext, history: matching.history)
    ) == .stopActiveSession)
    #expect(YouTubeMusicPlaybackSessionPolicy.queueUpdate(
        currentQueueEntryID: nil,
        queue: matching
    ) == .ignoreMismatchedSession)
}

@Test func queueUpdateDistinguishesTwoOccurrencesOfTheSameVideo() {
    let first = makeLocalSong(1, queueEntryID: "first")
    let second = makeLocalSong(1, queueEntryID: "second")
    let queue = YouTubeMusicQueueSnapshot(current: second)

    #expect(YouTubeMusicPlaybackSessionPolicy.queueUpdate(
        currentQueueEntryID: first.queueEntryID,
        queue: queue
    ) == .ignoreMismatchedSession)
    #expect(YouTubeMusicPlaybackSessionPolicy.queueUpdate(
        currentQueueEntryID: second.queueEntryID,
        queue: queue
    ) == .updateActiveQueue)
}

@Test func miniPlayerVisibilityAndFocusFollowTheSameActiveSession() {
    #expect(YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
        hasActiveSession: true,
        isFullScreenPresented: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
        hasActiveSession: true,
        isFullScreenPresented: true
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
        hasActiveSession: false,
        isFullScreenPresented: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
        hasActiveSession: false,
        isFullScreenPresented: true
    ))
    #expect(YouTubeMusicPlaybackSessionPolicy.shouldRestoreMiniPlayerFocus(
        hasActiveSession: true,
        originWasMiniPlayer: true
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldRestoreMiniPlayerFocus(
        hasActiveSession: true,
        originWasMiniPlayer: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldRestoreMiniPlayerFocus(
        hasActiveSession: false,
        originWasMiniPlayer: true
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldRestoreMiniPlayerFocus(
        hasActiveSession: false,
        originWasMiniPlayer: false
    ))
}

@Test func nowPlayingRestoresOnlyInitialOrMissingFocusOutsideChoosers() {
    #expect(YouTubeMusicPlaybackSessionPolicy.shouldRestoreNowPlayingFocus(
        isInitialFocusPending: true,
        focusIsMissing: false,
        isChooserPresented: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldRestoreNowPlayingFocus(
        isInitialFocusPending: false,
        focusIsMissing: false,
        isChooserPresented: false
    ))
    #expect(YouTubeMusicPlaybackSessionPolicy.shouldRestoreNowPlayingFocus(
        isInitialFocusPending: false,
        focusIsMissing: true,
        isChooserPresented: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldRestoreNowPlayingFocus(
        isInitialFocusPending: true,
        focusIsMissing: true,
        isChooserPresented: true
    ))
}

@Test func unavailableTitleAndExpiredURLNeverValidateAnOldCommand() {
    let expiredRequestID = UUID()
    let replacementRequestID = UUID()
    var generation = YouTubeMusicQueueGeneration()
    let expiredToken = generation.next()
    let replacementToken = generation.next()

    #expect(!YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: expiredRequestID,
        activeRequestID: replacementRequestID,
        token: expiredToken,
        generation: generation,
        isCancelled: false
    ))
    #expect(!YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: replacementRequestID,
        activeRequestID: replacementRequestID,
        token: expiredToken,
        generation: generation,
        isCancelled: false
    ))
    #expect(YouTubeMusicPlaybackSessionPolicy.acceptsCommand(
        requestID: replacementRequestID,
        activeRequestID: replacementRequestID,
        token: replacementToken,
        generation: generation,
        isCancelled: false
    ))
}

@Test func failureKindDistinguishesCurrentNextAndStartupFailures() {
    #expect(YouTubeMusicPlaybackSessionPolicy.failureKind(
        modelExists: true,
        modelFailed: false,
        retryItemExists: true
    ) == .next)
    #expect(YouTubeMusicPlaybackSessionPolicy.failureKind(
        modelExists: true,
        modelFailed: true,
        retryItemExists: true
    ) == .current)
    #expect(YouTubeMusicPlaybackSessionPolicy.failureKind(
        modelExists: true,
        modelFailed: false,
        retryItemExists: false
    ) == .current)
    #expect(YouTubeMusicPlaybackSessionPolicy.failureKind(
        modelExists: false,
        modelFailed: false,
        retryItemExists: false
    ) == .startup)
}

@Test func remotePlayPauseHasOneOwnerBetweenEngineAndSwiftUI() {
    #expect(!YouTubeMusicPlaybackSessionPolicy.shouldHandlePlayPauseLocally(
        engineOwnsAudioNowPlaying: true
    ))
    #expect(YouTubeMusicPlaybackSessionPolicy.shouldHandlePlayPauseLocally(
        engineOwnsAudioNowPlaying: false
    ))
}

@Test func backgroundPolicyPausesOnlyMusicThatDisabledBackgroundAudio() {
    #expect(YouTubeMusicPlaybackPolicy.shouldPauseForBackground(
        isMusicPlayback: true,
        isEnabled: false,
        isBackgrounded: true
    ))
    #expect(!YouTubeMusicPlaybackPolicy.shouldPauseForBackground(
        isMusicPlayback: true,
        isEnabled: true,
        isBackgrounded: true
    ))
    #expect(!YouTubeMusicPlaybackPolicy.shouldPauseForBackground(
        isMusicPlayback: true,
        isEnabled: false,
        isBackgrounded: false
    ))
    #expect(!YouTubeMusicPlaybackPolicy.shouldPauseForBackground(
        isMusicPlayback: false,
        isEnabled: false,
        isBackgrounded: true
    ))
}
