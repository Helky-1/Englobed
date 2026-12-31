import Foundation

public enum IPTVPlaybackErrorPolicy: Sendable {
    public static func breakerEvent(
        for error: IPTVError,
        isCurrent: Bool,
        isCancelled: Bool
    ) -> IPTVCircuitBreakerEvent? {
        guard isCurrent, !isCancelled else { return nil }
        guard case .httpStatus(let code) = error,
              IPTVStreamBanSignal.isImmediateTripStatus(code)
        else {
            return nil
        }
        return .failure(statusCode: code, retryAfter: nil, forceOpen: true)
    }

    public static func breakerEvent(
        for error: Error,
        isCurrent: Bool,
        isCancelled: Bool
    ) -> IPTVCircuitBreakerEvent? {
        guard isCurrent, !isCancelled, !(error is CancellationError) else { return nil }
        guard let signal = IPTVStreamBanSignal.classify(message: error.localizedDescription) else {
            return nil
        }
        return .failure(
            statusCode: signal.statusCode,
            retryAfter: signal.retryAfter,
            forceOpen: true
        )
    }
}
