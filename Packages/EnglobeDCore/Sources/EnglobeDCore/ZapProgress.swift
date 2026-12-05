import Foundation

/// Phase visible du zapping IPTV. La publication vit hors du catalogue (`ZapPhaseModel`).
public enum ZapPhase: Equatable, Sendable {
    case idle
    case releasing(secondsLeft: Int)
    case connecting
    case buffering
    /// Reprise après coupure live (tentative courante / plafond).
    case reconnecting(attempt: Int, total: Int)
}

/// Progression EPG du programme en cours — pure, sans horloge UI.
public enum ZapProgress: Sendable {
    /// 0 avant `start`, 1 après `end`, proportionnel entre les deux. 0 si la durée n’est pas positive.
    public static func fraction(start: Date, end: Date, now: Date) -> Double {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return 0 }
        if now <= start { return 0 }
        if now >= end { return 1 }
        return now.timeIntervalSince(start) / span
    }

    /// Minutes entières restantes, arrondies au supérieur. Jamais négatif.
    public static func remainingMinutes(end: Date, now: Date) -> Int {
        let seconds = end.timeIntervalSince(now)
        guard seconds > 0 else { return 0 }
        return Int((seconds / 60).rounded(.up))
    }
}

/// Clé de texte de la pastille. `idle` n’a pas de libellé.
public enum ZapPhaseLabel: Sendable {
    public static func text(for phase: ZapPhase) -> String? {
        switch phase {
        case .idle:
            return nil
        case .releasing:
            return "Libération de la connexion…"
        case .connecting:
            return "Connexion…"
        case .buffering:
            return "Mise en mémoire tampon…"
        case .reconnecting:
            return "Reconnexion…"
        }
    }
}

/// Voisines de zapping, modulo, sans accès catalogue.
public enum ZapNeighbors: Sendable {
    /// `nil` si la liste a moins de deux chaînes, ou si `current` est hors bornes.
    public static func indices(count: Int, current: Int) -> (previous: Int, next: Int)? {
        guard count > 1, current >= 0, current < count else { return nil }
        let previous = (current - 1 + count) % count
        let next = (current + 1) % count
        return (previous, next)
    }
}
