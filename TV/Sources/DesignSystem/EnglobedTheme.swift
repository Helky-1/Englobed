import EnglobeDCore
import SwiftUI

/// The web app's look (packages/ui/theme.css, packages/web/src/styles.css), at a TV's scale:
/// the web app lays a TV out at 1280 × 720, and tvOS lays out at 1920 × 1080 points,
/// so every size here is the web app's CSS pixels × 1.5.
enum EnglobedTheme {
    static let scale: CGFloat = 1.5

    static var metrics: EnglobedMetrics { EnglobedMetrics(scale: scale) }

    /// CSS pixels to points.
    static func px(_ value: CGFloat) -> CGFloat { metrics.px(value) }

    /// The docked rail's width, which pages start beside and the hero's art runs under; nothing
    /// with the tabs across the top (Navigation: Top bar).
    /// With the top bar, a margin, so pages line up with its logo rather than meeting the screen's edge.
    /// Mis en cache — pas de `UserDefaults` dans le `body` ; invalider via `refreshNavigationInsets()`.
    static var railInset: CGFloat { navigationIsTop ? px(32) : px(80) }
    /// The tabs' height across the top, which pages start below.
    static var topBarInset: CGFloat { navigationIsTop ? px(64) : 0 }
    static var pageTopInset: CGFloat { navigationIsTop ? 0 : px(40) }

    private static var navigationIsTop: Bool = Preferences.string(.tvNavigation) == "top"

    /// Appeler quand `interface.tvNavigation` change (Preferences).
    static func refreshNavigationInsets() {
        navigationIsTop = Preferences.string(.tvNavigation) == "top"
    }

    /// The page's colour; the theme's background where the web app's theme set one.
    static var background: Color { custom.background ?? EnglobedDesign.defaultBackground }
    /// Focus ring — blanc systématique (T7), indépendant de l'accent personnalisé.
    static var ring: Color { EnglobedDesign.focus }
    static var brand500: Color { custom.accent ?? EnglobedDesign.defaultAccent }

    static var colors: EnglobedColorTokens {
        EnglobedColorTokens(
            background: background,
            surface: EnglobedDesign.opaqueSurface,
            surfaceElevated: gray800,
            glass: background.opacity(0.92),
            glassElevated: Color(white: 17 / 255).opacity(0.97),
            glassFade: background.opacity(0.55),
            scrim: Color.black.opacity(0.72),
            border: Color.white.opacity(0.1),
            textPrimary: EnglobedDesign.primaryText,
            textSecondary: EnglobedDesign.secondaryText,
            textTertiary: EnglobedDesign.tertiaryText,
            focusRing: ring,
            accent: brand500,
            live: EnglobedDesign.live,
            error: EnglobedDesign.error
        )
    }

    /// The web app's theme colours (Settings > Theme), applied as the app starts and when they change.
    struct Custom: Equatable {
        var accent: Color?
        var background: Color?
    }

    private(set) static var custom = Custom()

    /// Sets the theme from the synced `#rrggbb` colours; nil keeps the default.
    static func apply(accent: String?, background: String?) {
        // The web app takes a colour typed without its #.
        let hex = { (text: String) in JSON.color(text.hasPrefix("#") ? text : "#" + text) }
        let accentColor = accent.flatMap(hex)
        custom = Custom(
            accent: accentColor.map(Color.init),
            background: background.flatMap(hex).map(Color.init)
        )
    }
    // Contraste WCAG (voir `ContrastRatioTests`) : corps ≥ 4,5:1 ; éléments ≥ 3:1
    // sur `#0B0D10`, `gray800`, `gray900`.
    static let gray200 = Color(white: 209 / 255) // corps / labels
    static let gray300 = Color(white: 202 / 255) // corps secondaire
    static let gray400 = Color(white: 143 / 255) // méta / libellés (≥ 4,5:1)
    /// Séparateurs / puces uniquement — pas de texte (seuil large 3:1, pas AA corps).
    static let gray500 = Color(white: 110 / 255)
    static let gray700 = Color(white: 54 / 255)
    static let gray800 = Color(white: 28 / 255) // surface carte
    static let gray900 = Color(white: 16 / 255) // surface enfoncée
    static let star = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)

    /// Focus rings are 3 px on a TV, outside what they ring, 2 px off it.
    static var ringWidth: CGFloat { metrics.focusRingWidth }
    static var ringOffset: CGFloat { metrics.focusRingOffset }
}
