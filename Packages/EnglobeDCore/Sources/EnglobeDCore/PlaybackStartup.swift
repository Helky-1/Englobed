import Foundation

/// Timeout de démarrage de flux (player) — logique pure.
public enum PlaybackStartup: Sendable {
    /// Délai max avant message d’erreur (s).
    public static let timeoutSeconds: TimeInterval = 20
    /// Sonde courte du MPEG-TS en mode auto, distincte du timeout de 20 s.
    /// Passé ce délai sans première image, l’app peut relancer une fois en HLS.
    public static let formatProbeSeconds: TimeInterval = 8

    /// `true` si le flux n’a pas démarré dans le délai.
    public static func didTimeOut(
        loadBeganAt: TimeInterval,
        now: TimeInterval,
        hasStarted: Bool,
        hasFailure: Bool,
        timeout: TimeInterval = timeoutSeconds
    ) -> Bool {
        guard !hasStarted, !hasFailure else { return false }
        return now - loadBeganAt >= timeout
    }
}
