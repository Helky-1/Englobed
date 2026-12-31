import Foundation

/// Noyau métier pur du coupe-circuit IPTV, partagé par le breaker de lecture
/// (`IPTVPlaybackCircuitBreaker`) et le breaker catalogue/EPG (`IPTVCircuitBreaker`).
///
/// Value type synchrone : aucun verrou, aucune `Task`, aucune closure d'horloge.
/// Chaque opération temporelle reçoit explicitement sa valeur `Date`.
/// Le noyau ne connaît ni les owners playback, ni les providers, ni les tâches,
/// ni les identités UI : uniquement le seuil, le compteur d'échecs, le cooldown
/// et `Retry-After`.
public struct IPTVCircuitBreakerCore: Sendable {
    public var failureThreshold: Int
    public var defaultCooldown: TimeInterval
    public private(set) var failureCount: Int
    public private(set) var openUntil: Date?

    public init(failureThreshold: Int = 3, defaultCooldown: TimeInterval = 60) {
        self.failureThreshold = failureThreshold
        self.defaultCooldown = defaultCooldown
        failureCount = 0
        openUntil = nil
    }

    /// Autorise une requête si aucun cooldown n'est en cours.
    /// L'expiration du cooldown n'efface pas le compteur d'échecs.
    public mutating func allowRequest(now: Date) -> Bool {
        if let openUntil, now < openUntil { return false }
        openUntil = nil
        return true
    }

    /// Succès : remise à zéro du compteur d'échecs et de l'ouverture.
    public mutating func recordSuccess() {
        failureCount = 0
        openUntil = nil
    }

    /// Échec : incrément du compteur, ouverture immédiate pour 403/429/509,
    /// `forceOpen` (message « max connections ») ou seuil atteint.
    /// `Retry-After` est prioritaire sur le cooldown par défaut.
    public mutating func recordFailure(
        statusCode: Int?,
        retryAfter: TimeInterval?,
        forceOpen: Bool,
        now: Date
    ) {
        let cooldown = retryAfter ?? defaultCooldown
        let tripNow = forceOpen
            || (statusCode.map { IPTVStreamBanSignal.isImmediateTripStatus($0) } ?? false)
        if tripNow {
            openUntil = now.addingTimeInterval(cooldown)
            failureCount = failureThreshold
            return
        }
        failureCount += 1
        if failureCount >= failureThreshold {
            openUntil = now.addingTimeInterval(cooldown)
        }
    }
}
