import SwiftUI
import UIKit

enum GuideUIKitTheme {
    static let rowHeight: CGFloat = 144
    static let labelWidth: CGFloat = 480
    static let preferredHourWidth: CGFloat = 330
    /// Logo de la colonne chaîne du guide (96 × 56).
    static let channelLogoSize = CGSize(width: 96, height: 56)
    /// Logo des voisins du bandeau de zapping — taille historique préservée.
    static let logoSize = CGSize(width: 120, height: 68)
    static let gutter: CGFloat = 16
    /// Largeur de texte minimale pour qu'un titre de programme reste lisible.
    /// En dessous, la cellule est affichée sans texte (titre conservé en VoiceOver).
    static let minimumReadableTitleWidth: CGFloat = 120
    static let contentBottom: CGFloat = 24
    static let headerHeight: CGFloat = 112
    static let headerLaneHeight: CGFloat = 96
    static let nowBadgeHeight: CGFloat = 36

    static var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
    }

    static var increaseContrast: Bool {
        UIAccessibility.isDarkerSystemColorsEnabled
    }

    /// Surfaces des lanes — token applicatif existant, inchangé.
    static var surface: UIColor {
        UIColor(EnglobedDesign.opaqueSurface)
    }

    // MARK: Palette Direct (LiveTVStyle) — focus violet, texte clair

    static var primaryText: UIColor {
        increaseContrast ? .white : UIColor(LiveTVStyle.textPrimary)
    }

    static var secondaryText: UIColor {
        increaseContrast ? .white : UIColor(LiveTVStyle.textSecondary)
    }

    static var tertiaryText: UIColor {
        increaseContrast ? secondaryText : UIColor(LiveTVStyle.textSecondary)
    }

    /// Encre sur fond blanc (badge 4K) — token applicatif existant.
    static var ink: UIColor {
        UIColor(EnglobedDesign.ink)
    }

    /// Cellules « en cours » et ligne « maintenant » : violet clair.
    static var accent: UIColor {
        UIColor(LiveTVStyle.progress)
    }

    static var live: UIColor {
        UIColor(LiveTVStyle.progress)
    }

    static var focusBorder: UIColor {
        UIColor(LiveTVStyle.focusBorder)
    }

    /// Focus en aplat opaque avec « Réduire la transparence ».
    static var focusSolid: UIColor {
        UIColor(LiveTVStyle.focusSolid)
    }

    /// Dégradé de focus violet (40 % → 15 %) hors « Réduire la transparence ».
    static var focusGradientColors: [UIColor] {
        [
            UIColor(LiveTVStyle.focusBackgroundStrong),
            UIColor(LiveTVStyle.focusBackgroundSoft),
        ]
    }

    static func surface(alpha: CGFloat) -> UIColor {
        surface.withAlphaComponent(UIAccessibility.isReduceTransparencyEnabled ? 1 : alpha)
    }

    static func rowHeight(
        for traitCollection: UITraitCollection,
        base: CGFloat = rowHeight
    ) -> CGFloat {
        max(base, UIFontMetrics(forTextStyle: .body).scaledValue(for: base, compatibleWith: traitCollection))
    }

    static func headerHeight(for traitCollection: UITraitCollection) -> CGFloat {
        headerLaneHeight(for: traitCollection) + 16
    }

    static func headerLaneHeight(for traitCollection: UITraitCollection) -> CGFloat {
        let badgeHeight = nowBadgeHeight(for: traitCollection)
        let tickHeight = UIFontMetrics(forTextStyle: .caption2).scaledValue(for: 28, compatibleWith: traitCollection)
        return max(headerLaneHeight, badgeHeight + 4 + 12 + 8 + tickHeight)
    }

    static func nowBadgeHeight(for traitCollection: UITraitCollection) -> CGFloat {
        max(nowBadgeHeight, UIFontMetrics(forTextStyle: .caption2).scaledValue(for: nowBadgeHeight, compatibleWith: traitCollection))
    }

    static func font(
        _ style: UIFont.TextStyle,
        _ weight: UIFont.Weight = .regular
    ) -> UIFont {
        let base = UIFont.systemFont(ofSize: basePointSize(for: style), weight: weight)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }

    private static func basePointSize(for style: UIFont.TextStyle) -> CGFloat {
        switch style {
        case .title1: return 76
        case .title2: return 57
        case .title3: return 48
        case .headline: return 38
        case .callout: return 31
        case .caption1: return 25
        case .caption2: return 23
        default: return 29
        }
    }
}
