import Foundation
import IPTVKit

extension IPTVStore {
    /// Enregistrement synchrone MainActor : validation d'identité puis application
    /// atomiques dans la même opération, sans Task breaker ni séquence pending.
    func recordBreakerEvent(
        _ event: IPTVCircuitBreakerEvent,
        providerId: String,
        owner: IPTVPlaybackLease.Owner?,
        resolutionID: UUID?
    ) {
        let origin = IPTVCircuitBreakerEventOrigin(
            providerId: providerId,
            owner: owner,
            resolutionID: resolutionID
        )
        playbackCircuitBreaker(for: providerId).record(event, origin: origin)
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
