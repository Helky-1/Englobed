import Foundation
import IPTVKit

extension IPTVStore {
    @discardableResult
    func enqueueBreakerEvent(
        _ event: IPTVCircuitBreakerEvent,
        providerId: String,
        owner: IPTVPlaybackLease.Owner?,
        resolutionID: UUID?
    ) -> Task<Void, Never> {
        circuitBreaker(for: providerId).enqueue(
            event,
            origin: IPTVCircuitBreakerEventOrigin(
                providerId: providerId,
                owner: owner,
                resolutionID: resolutionID
            )
        )
    }

    func breakerEvent(
        for error: IPTVError,
        resolutionID: UUID,
        owner: IPTVPlaybackLease.Owner?
    ) -> IPTVCircuitBreakerEvent? {
        if let owner {
            return IPTVPlaybackErrorPolicy.breakerEvent(
                for: error,
                isCurrent: isCurrentResolution(resolutionID, owner: owner),
                isCancelled: Task.isCancelled
            )
        }
        return IPTVPrefetchPolicy.breakerEvent(
            for: error,
            resolutionID: resolutionID,
            latestResolutionID: latestPlayRequestPrefetchResolutionID,
            cancelled: Task.isCancelled
        )
    }

    func breakerEvent(
        for error: Error,
        resolutionID: UUID,
        owner: IPTVPlaybackLease.Owner?
    ) -> IPTVCircuitBreakerEvent? {
        if let owner {
            return IPTVPlaybackErrorPolicy.breakerEvent(
                for: error,
                isCurrent: isCurrentResolution(resolutionID, owner: owner),
                isCancelled: Task.isCancelled
            )
        }
        return IPTVPrefetchPolicy.breakerEvent(
            for: error,
            resolutionID: resolutionID,
            latestResolutionID: latestPlayRequestPrefetchResolutionID,
            cancelled: Task.isCancelled
        )
    }
}
