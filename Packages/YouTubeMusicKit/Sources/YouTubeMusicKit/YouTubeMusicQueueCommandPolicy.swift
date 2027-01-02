import Foundation

public enum YouTubeMusicQueueCommandKind: Equatable, Sendable {
    case next
    case previous
    case externalRecommendation
}

public enum YouTubeMusicQueueCommandRejection: Equatable, Sendable {
    case missingSession
    case staleSession
    case ambiguousCommand
    case invalidTarget
    case queueUnavailable
    case queueOccurrenceCollision
    case unexpectedDomain
}

public enum YouTubeMusicQueueCommandDecision: Equatable, Sendable {
    case accept(kind: YouTubeMusicQueueTransitionKind, requestID: UUID)
    case reject(YouTubeMusicQueueCommandRejection)
}

public enum YouTubeMusicQueueLegacyCommandDecision: Equatable, Sendable {
    case accept
    case reject(YouTubeMusicQueueCommandRejection)
}

public enum YouTubeMusicQueueCommandPolicy: Sendable {
    public static func decide(
        kind: YouTubeMusicQueueCommandKind?,
        requestID: UUID?,
        activeRequestID: UUID?,
        targetQueueEntryID: String?,
        queue: YouTubeMusicQueueSnapshot?
    ) -> YouTubeMusicQueueCommandDecision {
        guard let requestID, let activeRequestID else {
            return .reject(.missingSession)
        }
        guard requestID == activeRequestID else {
            return .reject(.staleSession)
        }
        guard let kind else {
            return .reject(.ambiguousCommand)
        }
        guard let targetQueueEntryID, !targetQueueEntryID.isEmpty else {
            return .reject(.invalidTarget)
        }
        switch kind {
        case .next:
            return .accept(kind: .next, requestID: requestID)
        case .previous:
            return .accept(kind: .previous, requestID: requestID)
        case .externalRecommendation:
            guard let queue else {
                return .reject(.queueUnavailable)
            }
            let occurrenceIDs = [queue.current].compactMap { $0?.queueEntryID }
                + queue.upNext.map(\.queueEntryID)
                + queue.history.map(\.queueEntryID)
            guard !occurrenceIDs.contains(targetQueueEntryID) else {
                return .reject(.queueOccurrenceCollision)
            }
            return .accept(kind: .recommendation, requestID: requestID)
        }
    }

    public static func decideLegacy(
        requestID: UUID?,
        activeRequestID: UUID?,
        activeRequestIsYouTube: Bool,
        activeRequestIsMusic: Bool,
        targetIsYouTube: Bool,
        targetIsMusic: Bool,
        hasKindPayload: Bool
    ) -> YouTubeMusicQueueLegacyCommandDecision {
        guard let requestID, let activeRequestID else {
            return .reject(.missingSession)
        }
        guard requestID == activeRequestID else {
            return .reject(.staleSession)
        }
        guard activeRequestIsYouTube,
              !activeRequestIsMusic,
              targetIsYouTube,
              !targetIsMusic,
              !hasKindPayload
        else {
            return .reject(.unexpectedDomain)
        }
        return .accept
    }
}
