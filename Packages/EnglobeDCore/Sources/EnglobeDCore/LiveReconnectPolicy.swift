import Foundation

/// Reprise après coupure d’une chaîne live déjà démarrée — logique pure.
///
/// Indépendant d’IPTVKit : l’app mappe `IPTVStreamFormat` vers `Format`.
public enum LiveReconnectPolicy: Sendable {
    /// Préférence / format concret (miroir de l’enum persisté côté app).
    public enum Format: String, Sendable, Equatable {
        case auto
        case ts
        case hls
    }

    public enum Decision: Sendable, Equatable {
        case retry(after: TimeInterval, format: Format)
        case giveUp
    }

    /// Tentatives max (délais 1 / 2 / 4 / 8 s).
    public static let maxAttempts = 4
    /// Lecture continue aussi longue → le compteur d’essais repart à zéro.
    public static let stableResetSeconds: TimeInterval = 30
    public static let delays: [TimeInterval] = [1, 2, 4, 8]

    /// - Parameters:
    ///   - attempt: numéro de la tentative à engager (1…4). Remis à 1 si `stableSeconds` ≥ 30.
    ///   - banSignal: 429 / 509 / 403 / max connections → jamais de reprise.
    ///   - networkOnline: si `false`, renvoie `.retry` **sans** consommer la tentative (délai 0 =
    ///     attendre le retour réseau côté app).
    ///   - format: préférence courante ; en `.auto`, HLS à partir de la 3ᵉ tentative.
    public static func decide(
        attempt: Int,
        stableSeconds: TimeInterval,
        banSignal: Bool,
        networkOnline: Bool,
        format: Format
    ) -> Decision {
        if banSignal { return .giveUp }

        let effective = stableSeconds >= stableResetSeconds ? 1 : attempt
        guard effective >= 1, effective <= maxAttempts else { return .giveUp }

        let resolved = resolvedFormat(preference: format, attempt: effective)
        // Hors ligne : même décision `.retry`, délai 0 — l’app attend le réseau sans avancer le compteur.
        if !networkOnline {
            return .retry(after: 0, format: resolved)
        }

        let delay = delays[effective - 1]
        return .retry(after: delay, format: resolved)
    }

    /// Format concret à ouvrir pour une tentative donnée.
    public static func resolvedFormat(preference: Format, attempt: Int) -> Format {
        switch preference {
        case .ts: return .ts
        case .hls: return .hls
        case .auto: return attempt >= 3 ? .hls : .ts
        }
    }
}
