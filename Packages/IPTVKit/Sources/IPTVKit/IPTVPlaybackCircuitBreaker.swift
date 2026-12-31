import Foundation

/// Coupe-circuit de lecture playback : confiné au MainActor, propriétaire exclusif
/// de son état métier. Aucune opération `NSLock`, aucune `Task` interne, aucun
/// backlog asynchrone : la validation d'identité et l'application de l'événement
/// sont atomiques dans la même opération synchrone MainActor, en O(1).
@MainActor
public final class IPTVPlaybackCircuitBreaker {
    private var core: IPTVCircuitBreakerCore
    private let validity: IPTVCircuitBreakerEventValidity

    public init(
        failureThreshold: Int = 3,
        defaultCooldown: TimeInterval = 60,
        validity: IPTVCircuitBreakerEventValidity
    ) {
        core = IPTVCircuitBreakerCore(
            failureThreshold: failureThreshold,
            defaultCooldown: defaultCooldown
        )
        self.validity = validity
    }

    public var failureCount: Int { core.failureCount }
    public var openUntil: Date? { core.openUntil }

    /// Autorise une ouverture de flux si aucun cooldown n'est en cours.
    public func allowRequest(now: Date = Date()) -> Bool {
        core.allowRequest(now: now)
    }

    /// Enregistre un événement de lecture de manière synchrone et atomique.
    ///
    /// Frontière de linéarisation : si l'annulation est observée à l'entrée,
    /// aucun événement n'est réservé ni appliqué ; un événement accepté après
    /// ce contrôle est logiquement antérieur à toute annulation ultérieure et
    /// une mutation déjà engagée n'est pas annulée rétroactivement.
    public func record(
        _ event: IPTVCircuitBreakerEvent,
        origin: IPTVCircuitBreakerEventOrigin,
        now: Date = Date()
    ) {
        guard !Task.isCancelled else { return }
        guard validity.isCurrent(origin) else { return }
        switch event {
        case .success:
            core.recordSuccess()
        case .failure(let statusCode, let retryAfter, let forceOpen):
            core.recordFailure(
                statusCode: statusCode,
                retryAfter: retryAfter,
                forceOpen: forceOpen,
                now: now
            )
        case .skip:
            break
        }
    }
}
