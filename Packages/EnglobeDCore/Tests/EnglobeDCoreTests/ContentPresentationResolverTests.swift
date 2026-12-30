import Testing
@testable import EnglobeDCore

@Test func t01OnlineWithoutOfflineContentReturnsBasePhase() {
    let basePhases: [ContentPhase] = [.loading, .content, .empty, .error, .offline]
    for basePhase in basePhases {
        #expect(
            ContentPresentationResolver.resolve(
                basePhase: basePhase,
                isOffline: false,
                hasContentForOfflinePresentation: false
            ) == basePhase
        )
    }
}

@Test func t02OnlineWithOfflineContentReturnsBasePhase() {
    let basePhases: [ContentPhase] = [.loading, .content, .empty, .error, .offline]
    for basePhase in basePhases {
        #expect(
            ContentPresentationResolver.resolve(
                basePhase: basePhase,
                isOffline: false,
                hasContentForOfflinePresentation: true
            ) == basePhase
        )
    }
}

@Test func t03OfflineWithoutOfflineContentReturnsBasePhase() {
    let basePhases: [ContentPhase] = [.loading, .content, .empty, .error, .offline]
    for basePhase in basePhases {
        #expect(
            ContentPresentationResolver.resolve(
                basePhase: basePhase,
                isOffline: true,
                hasContentForOfflinePresentation: false
            ) == basePhase
        )
    }
}

@Test func t04OfflineWithOfflineContentReturnsOfflineForEveryBasePhase() {
    let basePhases: [ContentPhase] = [.loading, .content, .empty, .error, .offline]
    for basePhase in basePhases {
        #expect(
            ContentPresentationResolver.resolve(
                basePhase: basePhase,
                isOffline: true,
                hasContentForOfflinePresentation: true
            ) == .offline
        )
    }
}

@Test func t05ResolutionIsIdempotent() {
    let basePhases: [ContentPhase] = [.loading, .content, .empty, .error, .offline]
    let combinations = [
        (isOffline: false, hasContentForOfflinePresentation: false),
        (isOffline: false, hasContentForOfflinePresentation: true),
        (isOffline: true, hasContentForOfflinePresentation: false),
        (isOffline: true, hasContentForOfflinePresentation: true),
    ]
    for basePhase in basePhases {
        for combination in combinations {
            let first = ContentPresentationResolver.resolve(
                basePhase: basePhase,
                isOffline: combination.isOffline,
                hasContentForOfflinePresentation: combination.hasContentForOfflinePresentation
            )
            let second = ContentPresentationResolver.resolve(
                basePhase: first,
                isOffline: combination.isOffline,
                hasContentForOfflinePresentation: combination.hasContentForOfflinePresentation
            )
            #expect(second == first)
        }
    }
}

@Test func t06OfflineBasePhaseRemainsOfflineOnline() {
    #expect(
        ContentPresentationResolver.resolve(
            basePhase: .offline,
            isOffline: false,
            hasContentForOfflinePresentation: true
        ) == .offline
    )
}

@Test func t07ContentPhaseResolverStillPreservesContent() {
    #expect(
        ContentPhaseResolver.resolve(
            isOffline: true,
            hasContent: true,
            isLoading: false,
            hasError: false
        ) == .content
    )
    #expect(
        ContentPhaseResolver.resolve(
            isOffline: false,
            hasContent: true,
            isLoading: true,
            hasError: false
        ) == .content
    )
    #expect(
        ContentPhaseResolver.resolve(
            isOffline: false,
            hasContent: true,
            isLoading: false,
            hasError: true
        ) == .content
    )
    #expect(
        ContentPhaseResolver.resolve(
            isOffline: true,
            hasContent: true,
            isLoading: true,
            hasError: true
        ) == .content
    )
}
