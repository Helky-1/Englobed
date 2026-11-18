/// Quatre états d’écran de données (+ contenu déjà affiché pendant un rafraîchissement).
public enum ContentPhase: Equatable, Sendable {
    case loading
    case content
    case empty
    case error
    case offline
}

/// Résout la phase sans masquer du contenu déjà présent pendant un refresh.
public enum ContentPhaseResolver: Sendable {
    public static func resolve(
        isOffline: Bool,
        hasContent: Bool,
        isLoading: Bool,
        hasError: Bool
    ) -> ContentPhase {
        // Contenu déjà là : on le garde (SWR) même hors ligne / en erreur de refresh.
        if hasContent { return .content }
        if isOffline { return .offline }
        if isLoading { return .loading }
        if hasError { return .error }
        return .empty
    }
}
