/// Table de comportement du bouton Menu (Back) — logique pure, sans UI.
///
/// Priorité (du plus local au plus global) :
/// 1. Fermeture d’une feuille / menu / panneau
/// 2. Masquage des overlays du player (contrôles, skip, panneaux)
/// 3. Fermeture du player
/// 4. Retour fiche → liste (pop navigation)
/// 5. Onglet racine ≠ Accueil → Accueil
/// 6. Accueil → quitter (éventuellement après second appui si anti-sortie)
public enum ShellMenuContext: Equatable, Sendable {
    /// Feuille, menu système, panneau latéral, etc.
    case dismissibleOverlay
    /// Overlays de lecture visibles (chrome, panneau, skip…).
    case playerOverlayVisible
    /// Lecture en cours, overlays déjà masqués.
    case playerRoot
    /// Pile de navigation non vide (fiche / sous-page).
    case nestedNavigation
    /// Première page d’un onglet.
    case rootTab(isHome: Bool)
}

public enum ShellMenuAction: Equatable, Sendable {
    case dismissOverlay
    case hidePlayerOverlay
    case closePlayer
    case popNavigation
    case goHome
    /// Laisser le système quitter (ou second Back déjà armé).
    case allowExit
    /// Armer le « Back encore pour quitter » sans quitter.
    case armExit
}

public enum ShellMenuBehavior: Sendable {
    /// Décide l’action Menu pour un contexte donné.
    public static func action(
        _ context: ShellMenuContext,
        preventAccidentalExit: Bool = true,
        exitArmed: Bool = false
    ) -> ShellMenuAction {
        switch context {
        case .dismissibleOverlay:
            return .dismissOverlay
        case .playerOverlayVisible:
            return .hidePlayerOverlay
        case .playerRoot:
            return .closePlayer
        case .nestedNavigation:
            return .popNavigation
        case .rootTab(let isHome):
            if !isHome { return .goHome }
            if preventAccidentalExit && !exitArmed { return .armExit }
            return .allowExit
        }
    }
}
