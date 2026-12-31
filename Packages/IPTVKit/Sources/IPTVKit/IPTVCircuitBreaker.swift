import Foundation

/// Coupe-circuit catalogue / EPG : actor dédié partageant le noyau métier
/// `IPTVCircuitBreakerCore`. L'isolation actor sérialise les accès ; aucune
/// séquence brute n'est exposée et aucun état n'est partagé entre providers
/// ou entre instances.
public actor IPTVCircuitBreaker {
    private var core: IPTVCircuitBreakerCore

    public init(failureThreshold: Int = 3, defaultCooldown: TimeInterval = 60) {
        core = IPTVCircuitBreakerCore(
            failureThreshold: failureThreshold,
            defaultCooldown: defaultCooldown
        )
    }

    public var failureThreshold: Int {
        get { core.failureThreshold }
        set { core.failureThreshold = newValue }
    }

    public var defaultCooldown: TimeInterval {
        get { core.defaultCooldown }
        set { core.defaultCooldown = newValue }
    }

    public func allowRequest(now: Date = Date()) -> Bool {
        core.allowRequest(now: now)
    }

    public func recordSuccess() {
        core.recordSuccess()
    }

    /// `forceOpen` : message « max connections » sans code HTTP, ou trip explicite.
    public func recordFailure(
        statusCode: Int?,
        retryAfter: TimeInterval?,
        forceOpen: Bool = false,
        now: Date = Date()
    ) {
        core.recordFailure(
            statusCode: statusCode,
            retryAfter: retryAfter,
            forceOpen: forceOpen,
            now: now
        )
    }
}
