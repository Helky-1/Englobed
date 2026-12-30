import SwiftUI

extension EnglobedDesign {
    static let space8: CGFloat = 8
    static let space16: CGFloat = 16
    static let space24: CGFloat = 24
    static let space32: CGFloat = 32
    static let space40: CGFloat = 40
    static let space48: CGFloat = 48
    static let space64: CGFloat = 64
    static let space80: CGFloat = 80
    static let pageHorizontalMargin: CGFloat = 80
    static let pageVerticalMargin: CGFloat = 60
    static let thumbnailRadius: CGFloat = 20
    static let panelRadius: CGFloat = 32
    static let badgeRadius: CGFloat = 8
    static let qualityBadgeHeight: CGFloat = 40
    static let badgeHorizontalPadding: CGFloat = 12
    static let badgeVerticalPadding: CGFloat = 6
    static let badgeIconSize: CGFloat = 24
    static let badgeDotSize: CGFloat = 8
    static let selectionBadgeSize: CGFloat = 40
    static let selectionIconSize: CGFloat = 30
    static let cardProgressBottomPadding: CGFloat = 10
    static let cardBadgeTrailingPadding: CGFloat = 12
    static let cardBadgeBottomPadding: CGFloat = 22
    static let sectionSpacing: CGFloat = space48
    static let railSpacing: CGFloat = 32
    static let pageMargin: CGFloat = 64
    static let rowCornerRadius: CGFloat = 12
    static let controlCornerRadius: CGFloat = 14
    static let controlHeight: CGFloat = 60
    static let primaryControlHeight: CGFloat = 72
    static let videoCardSize = CGSize(width: 384, height: 216)
    static let collectionArtworkSize: CGFloat = 252
    static let songArtworkSize: CGFloat = 84
    static let songRowHeight: CGFloat = 108
    static let columnSpacing: CGFloat = 40
    static let rowSpacing: CGFloat = 64
    static let gridWidth3: CGFloat = 560
    static let gridWidth4: CGFloat = 410
    static let gridWidth5: CGFloat = 320
    static let gridWidth6: CGFloat = 260
    // Jetons de focus — valeurs centralisées dans EnglobedMetrics (LOT 3.3, A2), délégations à valeur identique.
    static var focusReserve: CGFloat { EnglobedTheme.metrics.railFocusReserve }
    static var commandFocusScale: CGFloat { EnglobedTheme.metrics.commandFocusScale }
    static var cardFocusScale: CGFloat { EnglobedTheme.metrics.cardFocusScale }
    static var focusShadowOpacity: Double { EnglobedTheme.metrics.commandFocusShadowOpacity }
    static var focusShadowRadius: CGFloat { EnglobedTheme.metrics.commandFocusShadowRadius }
    static var focusShadowY: CGFloat { EnglobedTheme.metrics.commandFocusShadowY }
}
