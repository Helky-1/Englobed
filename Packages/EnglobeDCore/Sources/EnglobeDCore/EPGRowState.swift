import Foundation

/// Raison d’indisponibilité du guide pour une rangée de chaîne.
public enum EPGUnavailableReason: Equatable, Sendable {
    /// Aucun programme joint pour cette chaîne (guide chargé, pas d’entrée).
    case noMatch
    /// Téléchargement / parse XMLTV en échec ; nouvel essai dans N minutes.
    case downloadFailed(retryInMinutes: Int)
}

/// Trois états visibles d’une rangée guide / now-next (logique pure).
public enum EPGRowState: Equatable, Sendable {
    case loading
    case unavailable(EPGUnavailableReason)
    case loaded

    /// Décide l’état à partir de la couverture locale, du prefetch et du backoff XMLTV.
    ///
    /// Priorité : programmes → chargé ; sinon prefetch → chargement ; sinon backoff → échec ;
    /// sinon pas de guide pour cette chaîne.
    public static func decide(
        hasProgrammes: Bool,
        isPrefetching: Bool,
        downloadFailedRetryMinutes: Int?
    ) -> EPGRowState {
        if hasProgrammes { return .loaded }
        if isPrefetching { return .loading }
        if let minutes = downloadFailedRetryMinutes, minutes > 0 {
            return .unavailable(.downloadFailed(retryInMinutes: minutes))
        }
        return .unavailable(.noMatch)
    }
}
