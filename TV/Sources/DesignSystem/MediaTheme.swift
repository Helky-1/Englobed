import SwiftUI

extension EnglobedTheme {
    // Jetons de focus « media » actifs — valeurs centralisées dans EnglobedMetrics
    // (LOT 3.3, arbitrage A2) : délégations à valeur strictement identique.
    // Les 30 autres jetons de ce fichier étaient dormants (zéro consommateur vérifié
    // repo-wide le 30/12/2026, patterns MediaTheme./Theme./EnglobedTheme. et hors Swift)
    // et ont été supprimés (arbitrage A1) ; confirmation par compilation en Phase 6.

    static var focusReserve: CGFloat { metrics.mediaFocusReserve }
    static var focusRingWidth: CGFloat { metrics.mediaFocusRingWidth }
    static var focusRingOffset: CGFloat { metrics.mediaFocusRingOffset }
    static var focusShadowRadius: CGFloat { metrics.mediaFocusShadowRadius }
    static var focusShadowOffset: CGFloat { metrics.mediaFocusShadowOffset }
}
