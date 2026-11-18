import Foundation

/// Verrou anti double-appui / transitions (player, onglets, zap).
public enum InteractionGate: Sendable {
    /// Délai par défaut entre deux actions navigantes (s).
    public static let defaultCooldown: TimeInterval = 0.45
    /// Aligné sur le debounce zap IPTV (phase 2).
    public static let zapCooldown: TimeInterval = 0.4

    /// `true` si l’action peut partir maintenant.
    public static func shouldAccept(
        lastAcceptedAt: TimeInterval?,
        now: TimeInterval,
        cooldown: TimeInterval = defaultCooldown
    ) -> Bool {
        guard let last = lastAcceptedAt else { return true }
        return now - last >= cooldown
    }

    /// Nouvelle horodatage si accepté, sinon l’ancien.
    public static func accepting(
        lastAcceptedAt: TimeInterval?,
        now: TimeInterval,
        cooldown: TimeInterval = defaultCooldown
    ) -> (accepted: Bool, nextStamp: TimeInterval) {
        if shouldAccept(lastAcceptedAt: lastAcceptedAt, now: now, cooldown: cooldown) {
            return (true, now)
        }
        return (false, lastAcceptedAt ?? now)
    }
}
