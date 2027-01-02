import Foundation
import Testing
@testable import YouTubeMusicKit

private func restoration(
    _ previousPhase: YouTubeMusicPlaybackPhase,
    playerFinished: Bool,
    playerFailed: Bool = false,
    isCurrentPlayer: Bool = true,
    isTokenAccepted: Bool = true
) -> YouTubeMusicPlaybackRestoration {
    YouTubeMusicPlaybackSessionPolicy.rejectedTransitionRestoration(
        previousPhase: previousPhase,
        playerFinished: playerFinished,
        playerFailed: playerFailed,
        isCurrentPlayer: isCurrentPlayer,
        isTokenAccepted: isTokenAccepted
    )
}

@Test func rejectedTransitionRestoresEndedWithoutPrefetch() {
    let result = restoration(.ended, playerFinished: true)

    #expect(result == .ended)
    #expect(!result.allowsPrefetch)
}

@Test func rejectedTransitionRestoresLoadedOnlyWhenPlayerIsNotFinished() {
    let loaded = restoration(.loaded, playerFinished: false)
    let finishedDuringTransition = restoration(.loaded, playerFinished: true)

    #expect(loaded == .loaded)
    #expect(loaded.allowsPrefetch)
    #expect(finishedDuringTransition == .ended)
    #expect(!finishedDuringTransition.allowsPrefetch)
}

@Test func rejectedTransitionPrioritizesCurrentPlayerFailure() {
    let result = restoration(.ended, playerFinished: true, playerFailed: true)

    #expect(result == .failed)
    #expect(!result.allowsPrefetch)
}

@Test func rejectedTransitionDoesNotRestoreEndedAfterPlayerRestart() {
    let result = restoration(.ended, playerFinished: false)

    #expect(result == .loaded)
    #expect(result.allowsPrefetch)
}

@Test func rejectedTransitionIgnoresPlayerReplacementAndInvalidatedToken() {
    let replacement = restoration(.loaded, playerFinished: false, isCurrentPlayer: false)
    let staleToken = restoration(.loaded, playerFinished: false, isTokenAccepted: false)

    #expect(replacement == .ignore)
    #expect(staleToken == .ignore)
    #expect(!replacement.allowsPrefetch)
    #expect(!staleToken.allowsPrefetch)
}

@Test func rejectedTransitionNeverRestoresLoadingOrIdle() {
    for previousPhase in [YouTubeMusicPlaybackPhase.loading, .idle] {
        let result = restoration(previousPhase, playerFinished: false)
        #expect(result == .loaded)
    }

    let finished = restoration(.loading, playerFinished: true)
    #expect(finished == .ended)
    #expect(!finished.allowsPrefetch)
}

@Test func rejectedTransitionKeepsExistingSessionErrorFallback() {
    let healthyPlayer = restoration(.failed, playerFinished: false)
    let failedPlayer = restoration(.failed, playerFinished: false, playerFailed: true)

    #expect(healthyPlayer == .loaded)
    #expect(failedPlayer == .failed)
    #expect(!failedPlayer.allowsPrefetch)
}
