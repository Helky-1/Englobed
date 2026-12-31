import Foundation

public enum IPTVCircuitBreakerEvent: Equatable, Sendable {
    case success
    case failure(statusCode: Int?, retryAfter: TimeInterval?, forceOpen: Bool)
    case skip
}

public struct IPTVCircuitBreakerEventOrigin: Equatable, Sendable {
    public let providerId: String
    public let owner: IPTVPlaybackLease.Owner?
    public let resolutionID: UUID?

    public init(
        providerId: String,
        owner: IPTVPlaybackLease.Owner?,
        resolutionID: UUID?
    ) {
        self.providerId = providerId
        self.owner = owner
        self.resolutionID = resolutionID
    }
}

public final class IPTVCircuitBreakerEventValidity: @unchecked Sendable {
    private let lock = NSLock()
    private var latestOwner: IPTVPlaybackLease.Owner?
    private var latestOwnerProviderId: String?
    private var latestPlayRequestResolutionID: UUID?
    private var latestPrefetchResolutionID: UUID?

    public init() {}

    public func updatePlayback(
        owner: IPTVPlaybackLease.Owner?,
        providerId: String?
    ) {
        lock.withLock {
            latestOwner = owner
            latestOwnerProviderId = providerId
        }
    }

    public func updatePlayRequest(resolutionID: UUID?) {
        lock.withLock {
            latestPlayRequestResolutionID = resolutionID
        }
    }

    public func updatePrefetch(resolutionID: UUID?) {
        lock.withLock {
            latestPrefetchResolutionID = resolutionID
        }
    }

    func withValidity<T>(
        for origin: IPTVCircuitBreakerEventOrigin,
        _ body: (Bool) -> T
    ) -> T {
        lock.withLock {
            let isCurrent: Bool
            if let owner = origin.owner {
                isCurrent = latestOwner == owner
                    && latestOwnerProviderId == origin.providerId
                    && (origin.resolutionID.map { $0 == latestPlayRequestResolutionID } ?? true)
            } else if let resolutionID = origin.resolutionID {
                isCurrent = latestPrefetchResolutionID == resolutionID
            } else {
                isCurrent = false
            }
            return body(isCurrent)
        }
    }
}
