import Testing
@testable import EnglobeDCore

@Test func contentWinsOverRefreshAndOffline() {
    #expect(
        ContentPhaseResolver.resolve(isOffline: true, hasContent: true, isLoading: true, hasError: true)
            == .content
    )
}

@Test func emptyLoadingErrorOfflineWhenNoContent() {
    #expect(
        ContentPhaseResolver.resolve(isOffline: true, hasContent: false, isLoading: false, hasError: false)
            == .offline
    )
    #expect(
        ContentPhaseResolver.resolve(isOffline: false, hasContent: false, isLoading: true, hasError: false)
            == .loading
    )
    #expect(
        ContentPhaseResolver.resolve(isOffline: false, hasContent: false, isLoading: false, hasError: true)
            == .error
    )
    #expect(
        ContentPhaseResolver.resolve(isOffline: false, hasContent: false, isLoading: false, hasError: false)
            == .empty
    )
}
