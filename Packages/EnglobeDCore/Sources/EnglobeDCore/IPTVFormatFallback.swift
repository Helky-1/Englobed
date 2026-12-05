import Foundation

/// Décision pure de format live (TS d’abord, un seul repli HLS).
///
/// Indépendant d’IPTVKit : l’app mappe son enum persisté vers `Preference` / `Resolved`.
/// Un signal de ban (429 / 509 / 403 / max connections) interdit le repli.
public enum IPTVFormatFallback: Sendable {
    public enum Preference: String, Sendable, Equatable {
        case auto
        case ts
        case hls
    }

    /// Format concret d’URL (jamais `auto`).
    public enum Resolved: String, Sendable, Equatable {
        case ts
        case hls
    }

    public enum Step: Sendable, Equatable {
        case open(Resolved)
        /// Échec du premier essai TS, sans ban : même créneau, URL HLS, une seule fois.
        case retryHLS
        case stop
    }

    /// - Parameters:
    ///   - attempt: `0` avant ouverture, `1` après échec du premier essai, `≥ 2` déjà retenté.
    ///   - failureIsBan: ignoré quand `attempt == 0`.
    ///   - remembered: format qui a déjà démarré pour ce fournisseur (`nil` → TS en mode auto).
    public static func decide(
        preference: Preference,
        remembered: Resolved?,
        attempt: Int,
        failureIsBan: Bool
    ) -> Step {
        switch preference {
        case .hls:
            return attempt == 0 ? .open(.hls) : .stop
        case .ts:
            return attempt == 0 ? .open(.ts) : .stop
        case .auto:
            let first = remembered ?? .ts
            if attempt <= 0 { return .open(first) }
            if failureIsBan { return .stop }
            if attempt == 1, first == .ts { return .retryHLS }
            return .stop
        }
    }
}
