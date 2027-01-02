import Foundation
import Testing
@testable import YouTubeMusicKit

private func commandDecision(
    _ kind: YouTubeMusicQueueCommandKind?,
    requestID: UUID?,
    activeRequestID: UUID?,
    targetQueueEntryID: String? = "external",
    queue: YouTubeMusicQueueSnapshot? = nil
) -> YouTubeMusicQueueCommandDecision {
    YouTubeMusicQueueCommandPolicy.decide(
        kind: kind,
        requestID: requestID,
        activeRequestID: activeRequestID,
        targetQueueEntryID: targetQueueEntryID,
        queue: queue
    )
}

private func legacyCommandDecision(
    requestID: UUID?,
    activeRequestID: UUID?,
    activeRequestIsYouTube: Bool = true,
    activeRequestIsMusic: Bool = false,
    targetIsYouTube: Bool = true,
    targetIsMusic: Bool = false,
    hasKindPayload: Bool = false
) -> YouTubeMusicQueueLegacyCommandDecision {
    YouTubeMusicQueueCommandPolicy.decideLegacy(
        requestID: requestID,
        activeRequestID: activeRequestID,
        activeRequestIsYouTube: activeRequestIsYouTube,
        activeRequestIsMusic: activeRequestIsMusic,
        targetIsYouTube: targetIsYouTube,
        targetIsMusic: targetIsMusic,
        hasKindPayload: hasKindPayload
    )
}

@Test func directionlessCommandRejectsEveryTargetWithoutGuessing() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "up-next")],
        history: [makeLocalSong(3, queueEntryID: "history")]
    )

    for targetQueueEntryID in ["up-next", "history", "current", "unknown"] {
        #expect(commandDecision(
            nil,
            requestID: requestID,
            activeRequestID: requestID,
            targetQueueEntryID: targetQueueEntryID,
            queue: queue
        ) == .reject(.ambiguousCommand))
    }
}

@Test func legacyItemOnlyPayloadIsRejectedAsAmbiguous() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "up-next")]
    )

    #expect(commandDecision(
        nil,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "up-next",
        queue: queue
    ) == .reject(.ambiguousCommand))
}

@Test func commandRequiresSessionIdentifier() {
    let requestID = UUID()

    #expect(commandDecision(
        .next,
        requestID: nil,
        activeRequestID: requestID
    ) == .reject(.missingSession))
    #expect(commandDecision(
        .next,
        requestID: requestID,
        activeRequestID: nil
    ) == .reject(.missingSession))
    #expect(commandDecision(
        nil,
        requestID: nil,
        activeRequestID: nil
    ) == .reject(.missingSession))
    #expect(commandDecision(
        .externalRecommendation,
        requestID: nil,
        activeRequestID: nil
    ) == .reject(.missingSession))
}

@Test func commandRejectsStaleSessionBeforeConsideringPayload() {
    let staleRequestID = UUID()
    let activeRequestID = UUID()

    #expect(commandDecision(
        .next,
        requestID: staleRequestID,
        activeRequestID: activeRequestID
    ) == .reject(.staleSession))
    #expect(commandDecision(
        nil,
        requestID: staleRequestID,
        activeRequestID: activeRequestID
    ) == .reject(.staleSession))
}

@Test func explicitNextAndPreviousPreserveTransitionKind() {
    let requestID = UUID()

    #expect(commandDecision(
        .next,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "latest-queue-will-validate"
    ) == .accept(kind: .next, requestID: requestID))
    #expect(commandDecision(
        .previous,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "latest-queue-will-validate"
    ) == .accept(kind: .previous, requestID: requestID))
}

@Test func commandRejectsMissingOrEmptyTarget() {
    let requestID = UUID()

    #expect(commandDecision(
        .next,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: nil
    ) == .reject(.invalidTarget))
    #expect(commandDecision(
        .previous,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: ""
    ) == .reject(.invalidTarget))
    #expect(commandDecision(
        .externalRecommendation,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: nil
    ) == .reject(.invalidTarget))
}

@Test func explicitExternalRecommendationAcceptsUnknownOccurrence() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "up-next")],
        history: [makeLocalSong(3, queueEntryID: "history")]
    )

    #expect(commandDecision(
        .externalRecommendation,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "external",
        queue: queue
    ) == .accept(kind: .recommendation, requestID: requestID))
    #expect(commandDecision(
        nil,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "external",
        queue: queue
    ) == .reject(.ambiguousCommand))
}

@Test func externalRecommendationRejectsQueueOccurrenceCollisions() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "up-next")],
        history: [makeLocalSong(3, queueEntryID: "history")]
    )

    for targetQueueEntryID in ["current", "up-next", "history"] {
        #expect(commandDecision(
            .externalRecommendation,
            requestID: requestID,
            activeRequestID: requestID,
            targetQueueEntryID: targetQueueEntryID,
            queue: queue
        ) == .reject(.queueOccurrenceCollision))
    }
}

@Test func externalRecommendationRequiresQueueSnapshot() {
    let requestID = UUID()

    #expect(commandDecision(
        .externalRecommendation,
        requestID: requestID,
        activeRequestID: requestID,
        queue: nil
    ) == .reject(.queueUnavailable))
}

@Test func recommendationCollisionUsesQueueEntryIDAgainstSameVideoID() {
    let requestID = UUID()
    let current = makeLocalSong(1, queueEntryID: "current")
    let otherOccurrence = makeLocalSong(1, queueEntryID: "other-occurrence")
    let queue = YouTubeMusicQueueSnapshot(current: current)

    #expect(current.videoID == otherOccurrence.videoID)
    #expect(commandDecision(
        .externalRecommendation,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: current.queueEntryID,
        queue: queue
    ) == .reject(.queueOccurrenceCollision))
    #expect(commandDecision(
        .externalRecommendation,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: otherOccurrence.queueEntryID,
        queue: queue
    ) == .accept(kind: .recommendation, requestID: requestID))
}

@Test func legacyAcceptsOnlyNonMusicYouTubeItemOnlyCommands() {
    let requestID = UUID()

    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID
    ) == .accept)
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        activeRequestIsMusic: true
    ) == .reject(.unexpectedDomain))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        targetIsMusic: true
    ) == .reject(.unexpectedDomain))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        activeRequestIsYouTube: false
    ) == .reject(.unexpectedDomain))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        targetIsYouTube: false
    ) == .reject(.unexpectedDomain))
}

@Test func legacyRejectsMissingAndStaleSessions() {
    let requestID = UUID()
    let activeRequestID = UUID()

    #expect(legacyCommandDecision(
        requestID: nil,
        activeRequestID: activeRequestID
    ) == .reject(.missingSession))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: nil
    ) == .reject(.missingSession))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: activeRequestID
    ) == .reject(.staleSession))
}

@Test func legacyRejectsAnyKindPayloadWithoutInterpretingIt() {
    let requestID = UUID()

    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        hasKindPayload: true
    ) == .reject(.unexpectedDomain))
}

@Test func nextCommandHasSingleOwnerWhenBothAdaptersEvaluateIt() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        upNext: [makeLocalSong(2, queueEntryID: "up-next")]
    )

    #expect(commandDecision(
        .next,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "up-next",
        queue: queue
    ) == .accept(kind: .next, requestID: requestID))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        activeRequestIsMusic: true,
        targetIsMusic: true,
        hasKindPayload: true
    ) == .reject(.unexpectedDomain))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        activeRequestIsMusic: false,
        targetIsMusic: true,
        hasKindPayload: true
    ) == .reject(.unexpectedDomain))
}

@Test func previousCommandHasSingleOwnerWhenBothAdaptersEvaluateIt() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current"),
        history: [makeLocalSong(2, queueEntryID: "history")]
    )

    #expect(commandDecision(
        .previous,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "history",
        queue: queue
    ) == .accept(kind: .previous, requestID: requestID))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        activeRequestIsMusic: true,
        targetIsMusic: true,
        hasKindPayload: true
    ) == .reject(.unexpectedDomain))
}

@Test func legacyRequestIDIsRejectedByMusicOwner() {
    let legacyRequestID = UUID()
    let musicRequestID = UUID()

    #expect(commandDecision(
        .next,
        requestID: legacyRequestID,
        activeRequestID: musicRequestID,
        targetQueueEntryID: "up-next"
    ) == .reject(.staleSession))
    #expect(legacyCommandDecision(
        requestID: legacyRequestID,
        activeRequestID: legacyRequestID
    ) == .accept)
}

@Test func externalRecommendationIsNeverAcceptedByLegacy() {
    let requestID = UUID()
    let queue = YouTubeMusicQueueSnapshot(
        current: makeLocalSong(1, queueEntryID: "current")
    )

    #expect(commandDecision(
        .externalRecommendation,
        requestID: requestID,
        activeRequestID: requestID,
        targetQueueEntryID: "external",
        queue: queue
    ) == .accept(kind: .recommendation, requestID: requestID))
    #expect(legacyCommandDecision(
        requestID: requestID,
        activeRequestID: requestID,
        activeRequestIsMusic: true,
        targetIsMusic: true,
        hasKindPayload: true
    ) == .reject(.unexpectedDomain))
}

@Test func legacyRevalidationRejectsReplacementAndStop() {
    let originalRequestID = UUID()
    let replacementRequestID = UUID()

    #expect(legacyCommandDecision(
        requestID: originalRequestID,
        activeRequestID: originalRequestID
    ) == .accept)
    #expect(legacyCommandDecision(
        requestID: originalRequestID,
        activeRequestID: replacementRequestID
    ) == .reject(.staleSession))
    #expect(legacyCommandDecision(
        requestID: originalRequestID,
        activeRequestID: nil
    ) == .reject(.missingSession))
}
