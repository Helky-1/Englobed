import EnglobeDCore
import SwiftUI
import UIKit

/// The web app's look (packages/ui/theme.css, packages/web/src/styles.css), at a TV's scale:
/// the web app lays a TV out at 1280 × 720, and tvOS lays out at 1920 × 1080 points,
/// so every size here is the web app's CSS pixels × 1.5.
enum EnglobedTheme {
    static let scale: CGFloat = 1.5

    static var metrics: EnglobedMetrics { EnglobedMetrics(scale: scale) }
    static var typography: EnglobedTypography { EnglobedTypography(metrics: metrics) }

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
    static var background: Color { custom.background ?? Color(red: 7 / 255, green: 7 / 255, blue: 7 / 255) }
    /// `--ring`, brand-400: the one focus mark everywhere, a step lighter than the accent.
    static var ring: Color { custom.ring ?? Color(red: 159 / 255, green: 146 / 255, blue: 255 / 255) }
    static var brand500: Color { custom.accent ?? Color(red: 97 / 255, green: 82 / 255, blue: 223 / 255) }

    static var colors: EnglobedColorTokens {
        EnglobedColorTokens(
            background: background,
            surface: gray900,
            surfaceElevated: gray800,
            glass: background.opacity(0.92),
            glassElevated: Color(white: 17 / 255).opacity(0.97),
            glassFade: background.opacity(0.55),
            scrim: Color.black.opacity(0.72),
            border: Color.white.opacity(0.1),
            textPrimary: .white,
            textSecondary: gray300,
            textTertiary: gray400,
            focusRing: ring,
            accent: brand500,
            live: .red,
            error: Color(red: 1, green: 0.45, blue: 0.45)
        )
    }

    /// The web app's theme colours (Settings > Theme), applied as the app starts and when they change.
    struct Custom: Equatable {
        var accent: Color?
        var ring: Color?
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
            // brand-400 to the accent's 500: a third of the way to white.
            ring: accentColor.map { Color($0.mixed(with: .white, by: 0.35)) },
            background: background.flatMap(hex).map(Color.init)
        )
    }
    // Contraste WCAG (voir `ContrastRatioTests`) : corps ≥ 4,5:1 ; éléments ≥ 3:1
    // sur `#070707`, `gray800`, `gray900`.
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

    enum Weight { case regular, medium, semibold, bold, extrabold }

    static func fontName(for weight: Weight) -> String {
        switch weight {
        case .regular: return "Inter-Regular"
        case .medium: return "Inter-Medium"
        case .semibold: return "Inter-SemiBold"
        case .bold: return "Inter-Bold"
        case .extrabold: return "Inter-ExtraBold"
        }
    }

    /// Inter, bundled, by PostScript name so each weight resolves exactly; sizes in CSS pixels.
    static func font(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        .custom(fontName(for: weight), fixedSize: px(size))
    }

    /// SF Symbol — Inter ne porte pas les glyphes ; taille en CSS px comme `font`.
    static func symbol(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: px(size), weight: weight)
    }

    /// Chiffres / codes (pairing, diagnostics) — monospaced système, taille CSS px.
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: px(size), weight: weight, design: .monospaced)
    }

    // Tailwind → points après `font` (`px` × 1,5). HIG tvOS : corps ~29 pt, légendes ≥ 23 pt.
    // xs = 22 pt (tertiaire seul) ; sm/base = 28,5 pt (texte utile) ; lg+ au-dessus du corps.
    static let xs: CGFloat = 14.7
    static let sm: CGFloat = 19
    static let base: CGFloat = 19
    static let lg: CGFloat = 21
    static let xl: CGFloat = 22
    static let xl2: CGFloat = 24
    static let xl3: CGFloat = 30
}

private extension UIColor {
    func mixed(with other: UIColor, by share: CGFloat) -> UIColor {
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * share, green: g1 + (g2 - g1) * share,
                       blue: b1 + (b2 - b1) * share, alpha: a1 + (a2 - a1) * share)
    }
}
