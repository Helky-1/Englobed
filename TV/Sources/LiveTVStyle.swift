import SwiftUI

/// Jetons de style de l'écran **Direct** (IPTV) — seul fichier où ces couleurs sont
/// écrites. Les exceptions aux règles graphiques générales (focus violet, style de
/// focus personnalisé des cartes, cartes nues au repos) sont documentées dans
/// `docs/design-regles.md` et ne s'appliquent qu'à cet écran.
enum LiveTVStyle {
    // MARK: Fond

    static let backgroundTop = Color(hex: 0x10132A)
    static let backgroundBottom = Color(hex: 0x0A0C16)
    /// Réduire la transparence : fond uni.
    static let backgroundSolid = Color(hex: 0x10132A)
    static let halo = Color(hex: 0x2A2358)

    // MARK: Focus / sélection

    static let focusBorder = Color(hex: 0x7B68F5)
    static let focusBackgroundStrong = Color(hex: 0x7B68F5).opacity(0.40)
    static let focusBackgroundSoft = Color(hex: 0x7B68F5).opacity(0.15)
    /// Réduire la transparence : focus en aplat opaque.
    static let focusSolid = Color(hex: 0x3A3280)
    static let categorySelected = Color(hex: 0x8B7BFF).opacity(0.32)
    static let pillActiveStart = Color(hex: 0x8B7BFF)
    static let pillActiveEnd = Color(hex: 0x6A55E8)

    // MARK: Progression

    static let progress = Color(hex: 0x9F92FF)
    static let progressTrack = Color.white.opacity(0.20)

    // MARK: Textes

    static let textPrimary = Color(hex: 0xF4F6F8)
    static let textSecondary = Color(hex: 0xAEB4C8)
    static let textSecondaryFocused = Color(hex: 0xD9DCF0)
    static let logoInitials = Color.white

    // MARK: Métriques (mission §5/§6)

    static let cardCornerRadius: CGFloat = 22
    static let cardPadding: CGFloat = 20
    static let cardMinHeight: CGFloat = 250
    static let logoTileSize = CGSize(width: 128, height: 76)
    static let logoTileRadius: CGFloat = 16
    static let logoTilePadding: CGFloat = 8
    static let progressHeight: CGFloat = 8
    // Métriques de focus — valeurs centralisées dans EnglobedMetrics, variante « Direct »
    // (LOT 3.3, A2) : délégations à valeur strictement identique. Couleurs et layout Direct inchangés.
    static var focusBorderWidth: CGFloat { EnglobedTheme.metrics.directFocusBorderWidth }
    static var focusScale: CGFloat { EnglobedTheme.metrics.directFocusScale }
    static var pressedScale: CGFloat { EnglobedTheme.metrics.directPressedScale }
    static var focusShadowOpacity: Double { EnglobedTheme.metrics.directFocusShadowOpacity }
    static var focusShadowRadius: CGFloat { EnglobedTheme.metrics.directFocusShadowRadius }
    static var focusShadowY: CGFloat { EnglobedTheme.metrics.directFocusShadowY }
    static let menuWidth: CGFloat = 320
    static let menuHandleWidth: CGFloat = 72
    static let menuRowMinHeight: CGFloat = 64
    static let menuRowRadius: CGFloat = 16
    static let gridSpacing: CGFloat = 32
    static let menuAnimationDuration: Double = 0.25

    // MARK: Dégradés

    /// Dégradé à `angleDegrees` (convention CSS : 0° = vers le haut, sens horaire).
    static func gradient(angleDegrees: Double, colors: [Color]) -> LinearGradient {
        let radians = angleDegrees * Double.pi / 180
        let dx = CGFloat(sin(radians))
        let dy = CGFloat(-cos(radians))
        return LinearGradient(
            gradient: Gradient(colors: colors),
            startPoint: UnitPoint(x: 0.5 - dx / 2, y: 0.5 - dy / 2),
            endPoint: UnitPoint(x: 0.5 + dx / 2, y: 0.5 + dy / 2)
        )
    }

    /// Fond de carte focalisée : #7B68F5 de 40 % à 15 %, dégradé à 100°.
    static var focusBackgroundGradient: LinearGradient {
        gradient(angleDegrees: 100, colors: [focusBackgroundStrong, focusBackgroundSoft])
    }

    /// Pilule active Liste / Guide.
    static var activePillGradient: LinearGradient {
        gradient(angleDegrees: 90, colors: [pillActiveStart, pillActiveEnd])
    }

    // MARK: - Socle de focus partagé (LOT 3.4, arbitrage A9)
    // Logique unique pour LiveTVChromeButtonStyle et LiveTVCardFocusStyle.
    // Valeurs inchangées : pressedScale / focusScale / focusSolid / focusBackgroundGradient
    // (les numériques délèguent à EnglobedMetrics.direct*, LOT 3.3).
    // L'animation (.easeOut(Motion.fast) ou nil en Reduce Motion) reste posée
    // par chaque style : ligne triviale, pas de dépendance LiveTVStyle -> Motion ajoutée.

    static func focusFill(reduceTransparency: Bool) -> AnyShapeStyle {
        reduceTransparency
            ? AnyShapeStyle(focusSolid)
            : AnyShapeStyle(focusBackgroundGradient)
    }

    static func focusScaleValue(isPressed: Bool, focused: Bool, reduceMotion: Bool) -> CGFloat {
        if isPressed { return pressedScale }
        if focused, !reduceMotion { return focusScale }
        return 1
    }

    /// Tuile logo : teinte du nom, saturation 0,55, luminosité 0,45 → 0,30.
    static func logoTileGradient(hue: Double) -> LinearGradient {
        LinearGradient(
            gradient: Gradient(colors: [
                Color(hue: hue, saturation: 0.55, brightness: 0.45),
                Color(hue: hue, saturation: 0.55, brightness: 0.30),
            ]),
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Fond de l'écran Direct : dégradé vertical + halo radial (aucun halo ni dégradé
/// avec « Réduire la transparence »).
struct LiveTVBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Halo : centre 85 % / -10 %, rayon ≈ 1200 × 700 (ellipse obtenue en étirant
    /// horizontalement un disque de rayon 700 autour de son centre).
    private static let haloCenter = UnitPoint(x: 0.85, y: -0.10)
    private static let haloRadius: CGFloat = 700
    private static let haloHorizontalStretch: CGFloat = 1200 / 700

    var body: some View {
        if reduceTransparency {
            LiveTVStyle.backgroundSolid
        } else {
            ZStack {
                LinearGradient(
                    gradient: Gradient(colors: [LiveTVStyle.backgroundTop, LiveTVStyle.backgroundBottom]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    gradient: Gradient(colors: [LiveTVStyle.halo, LiveTVStyle.halo.opacity(0)]),
                    center: Self.haloCenter,
                    startRadius: 0,
                    endRadius: Self.haloRadius
                )
                .scaleEffect(x: Self.haloHorizontalStretch, y: 1, anchor: Self.haloCenter)
            }
        }
    }
}
