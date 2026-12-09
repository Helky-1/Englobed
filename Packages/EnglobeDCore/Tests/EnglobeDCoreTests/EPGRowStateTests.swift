import Testing
@testable import EnglobeDCore

@Test func epgRowStateLoadedWhenHasProgrammes() {
    #expect(
        EPGRowState.decide(hasProgrammes: true, isPrefetching: true, downloadFailedRetryMinutes: 5)
            == .loaded
    )
}

@Test func epgRowStateLoadingWhenPrefetchingWithoutProgrammes() {
    #expect(
        EPGRowState.decide(hasProgrammes: false, isPrefetching: true, downloadFailedRetryMinutes: nil)
            == .loading
    )
}

@Test func epgRowStateDownloadFailedTakesPriorityOverNoMatch() {
    #expect(
        EPGRowState.decide(hasProgrammes: false, isPrefetching: false, downloadFailedRetryMinutes: 12)
            == .unavailable(.downloadFailed(retryInMinutes: 12))
    )
}

@Test func epgRowStateNoMatchWhenIdleAndEmpty() {
    #expect(
        EPGRowState.decide(hasProgrammes: false, isPrefetching: false, downloadFailedRetryMinutes: nil)
            == .unavailable(.noMatch)
    )
    #expect(
        EPGRowState.decide(hasProgrammes: false, isPrefetching: false, downloadFailedRetryMinutes: 0)
            == .unavailable(.noMatch)
    )
}

@Test func epgRowStatePrefetchBeatsBackoff() {
    #expect(
        EPGRowState.decide(hasProgrammes: false, isPrefetching: true, downloadFailedRetryMinutes: 8)
            == .loading
    )
}

@Test func epgRowStateBootstrapPendingShowsLoading() {
    #expect(
        EPGRowState.decide(
            hasProgrammes: false,
            isPrefetching: false,
            downloadFailedRetryMinutes: nil,
            guideBootstrapPending: true
        ) == .loading
    )
}

@Test func epgRowStateBootstrapDoesNotOverrideProgrammes() {
    #expect(
        EPGRowState.decide(
            hasProgrammes: true,
            isPrefetching: false,
            downloadFailedRetryMinutes: nil,
            guideBootstrapPending: true
        ) == .loaded
    )
}
