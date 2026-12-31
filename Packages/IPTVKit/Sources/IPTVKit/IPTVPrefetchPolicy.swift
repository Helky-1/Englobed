import Foundation

public enum IPTVPrefetchPolicy: Sendable {
    public static func isCurrent(
        resolutionID: UUID,
        latestResolutionID: UUID?,
        cancelled: Bool
    ) -> Bool {
        !cancelled && latestResolutionID == resolutionID
    }

    public static func shouldApplySuccess(
        resolutionID: UUID,
        latestResolutionID: UUID?,
        cancelled: Bool
    ) -> Bool {
        isCurrent(
            resolutionID: resolutionID,
            latestResolutionID: latestResolutionID,
            cancelled: cancelled
        )
    }

    public static func breakerEvent(
        for error: IPTVError,
        resolutionID: UUID,
        latestResolutionID: UUID?,
        cancelled: Bool
    ) -> IPTVCircuitBreakerEvent? {
        guard isCurrent(
            resolutionID: resolutionID,
            latestResolutionID: latestResolutionID,
            cancelled: cancelled
        ) else {
            return nil
        }
        return IPTVPlaybackErrorPolicy.breakerEvent(
            for: error,
            isCurrent: true,
            isCancelled: false
        )
    }

    public static func breakerEvent(
        for error: Error,
        resolutionID: UUID,
        latestResolutionID: UUID?,
        cancelled: Bool
    ) -> IPTVCircuitBreakerEvent? {
        guard isCurrent(
            resolutionID: resolutionID,
            latestResolutionID: latestResolutionID,
            cancelled: cancelled
        ) else {
            return nil
        }
        return IPTVPlaybackErrorPolicy.breakerEvent(
            for: error,
            isCurrent: true,
            isCancelled: false
        )
    }
}
