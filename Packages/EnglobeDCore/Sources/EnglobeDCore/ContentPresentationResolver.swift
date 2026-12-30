/// Résout la phase présentée à l’écran à partir de la phase de données déjà calculée.
///
/// Règle unique : hors ligne, si du contenu est disponible pour la présentation offline,
/// la phase présentée est `.offline`, quelle que soit la phase de base. Dans tous les
/// autres cas, la phase de base est retournée inchangée. Ce helper ne recalcule jamais
/// la phase de données (déléguée à `ContentPhaseResolver`) et n’introduit aucune logique
/// de loading, d’erreur, de cache ou de reachability.
public enum ContentPresentationResolver: Sendable {
    public static func resolve(
        basePhase: ContentPhase,
        isOffline: Bool,
        hasContentForOfflinePresentation: Bool
    ) -> ContentPhase {
        if isOffline && hasContentForOfflinePresentation {
            return .offline
        }
        return basePhase
    }
}
