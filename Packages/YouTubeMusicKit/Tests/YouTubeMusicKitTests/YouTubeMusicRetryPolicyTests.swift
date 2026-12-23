import Testing
@testable import YouTubeMusicKit

@Test func currentModelFailureTakesPriorityOverAnOlderQueueFailure() {
    #expect(YouTubeMusicPlaybackSessionPolicy.retryAction(
        modelExists: true,
        modelFailed: true,
        retryItemExists: true,
        lastRequestExists: true
    ) == .retryCurrentModel)
}

@Test func queueFailureRetriesItsItemWhileTheCurrentModelStillPlays() {
    #expect(YouTubeMusicPlaybackSessionPolicy.retryAction(
        modelExists: true,
        modelFailed: false,
        retryItemExists: true,
        lastRequestExists: true
    ) == .retryQueuedItem)
}

@Test func startupFailureCanRetryTheModelOrRestartTheLastRequest() {
    #expect(YouTubeMusicPlaybackSessionPolicy.retryAction(
        modelExists: true,
        modelFailed: false,
        retryItemExists: false,
        lastRequestExists: true
    ) == .retryCurrentModel)
    #expect(YouTubeMusicPlaybackSessionPolicy.retryAction(
        modelExists: false,
        modelFailed: false,
        retryItemExists: true,
        lastRequestExists: true
    ) == .restartLastRequest)
}

@Test func emptySessionHasNoRetryTarget() {
    #expect(YouTubeMusicPlaybackSessionPolicy.retryAction(
        modelExists: false,
        modelFailed: false,
        retryItemExists: false,
        lastRequestExists: false
    ) == .none)
}
