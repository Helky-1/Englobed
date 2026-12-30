import SwiftUI

struct EnglobedMetrics: Equatable {
    let scale: CGFloat

    func px(_ value: CGFloat) -> CGFloat { value * scale }

    var pageMargin: CGFloat { px(40) }
    var pageInset: CGFloat { px(8) }
    var focusContentInset: CGFloat { px(20) }
    var focusRingWidth: CGFloat { px(3) }
    var focusRingOffset: CGFloat { px(2) }
    var borderWidth: CGFloat { px(1) }
    var cardCornerRadius: CGFloat { px(8) }
    var panelCornerRadius: CGFloat { px(16) }
    var cardFocusScale: CGFloat { 1.06 }
    var buttonFocusScale: CGFloat { 1.05 }
    var focusShadowRadius: CGFloat { px(14) }
    var focusShadowOffset: CGFloat { px(8) }
    var focusShadowOpacity: Double { 0.32 }

    // MARK: Variante « media » — valeurs historisées de MediaTheme.swift et MediaFocusStyle (LOT 3.3, A2)

    var mediaFocusRingWidth: CGFloat { 4 }
    var mediaFocusRingOffset: CGFloat { 4 }
    var mediaFocusShadowRadius: CGFloat { 21 }
    var mediaFocusShadowOffset: CGFloat { 12 }
    var mediaFocusShadowOpacity: Double { 0.32 }
    var mediaCardFocusScale: CGFloat { 1.06 }
    var mediaRowButtonFocusScale: CGFloat { 1.05 }
    var mediaFocusReserve: CGFloat { 16 }
    var mediaFocusAnimationDuration: Double { 0.18 }
    var mediaFocusReduceMotionDuration: Double { 0.01 }

    // MARK: Variante « commande » — valeurs historisées d'EnglobedDesign+Layout (RefonteCommandButtonBody)

    var commandFocusScale: CGFloat { 1.08 }
    var commandFocusShadowOpacity: Double { 0.6 }
    var commandFocusShadowRadius: CGFloat { 50 }
    var commandFocusShadowY: CGFloat { 24 }

    // MARK: Variante « rail » — réserve de défilement horizontal anti-clipping (EpisodeRail.swift:27)

    var railFocusReserve: CGFloat { 96 }

    // MARK: Variante « Direct » — exception produit documentée (LiveTVStyle.swift, couleurs inchangées)

    var directFocusScale: CGFloat { 1.03 }
    var directPressedScale: CGFloat { 0.98 }
    var directFocusShadowOpacity: Double { 0.40 }
    var directFocusShadowRadius: CGFloat { 30 }
    var directFocusShadowY: CGFloat { 18 }
    var directFocusBorderWidth: CGFloat { 3 }

    var railOpenWidth: CGFloat { px(576) }
    var railSolidShade: CGFloat { px(12 + 232 + 32) }
}
