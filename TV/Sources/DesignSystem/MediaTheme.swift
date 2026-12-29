import SwiftUI

extension EnglobedTheme {
    static let surface = Color(red: 17 / 255, green: 17 / 255, blue: 16 / 255)
    static let surfaceElevated = Color(red: 29 / 255, green: 28 / 255, blue: 26 / 255)
    static let textPrimary = Color(red: 244 / 255, green: 242 / 255, blue: 237 / 255)
    static let textOnPrimary = Color(red: 8 / 255, green: 8 / 255, blue: 7 / 255)
    static let textSecondary = Color(red: 199 / 255, green: 195 / 255, blue: 187 / 255)
    static let textTertiary = Color(red: 146 / 255, green: 141 / 255, blue: 132 / 255)
    static let border = Color.white.opacity(0.1)
    static var accent: Color { EnglobedTheme.brand500 }
    static var focusRing: Color { EnglobedTheme.ring }
    static var error: Color { EnglobedTheme.colors.error }

    static let pageMargin: CGFloat = 64
    static let sectionSpacing: CGFloat = 48
    static let railSpacing: CGFloat = 32
    static let cardSpacing: CGFloat = 24
    static let contentSpacing: CGFloat = 16
    static let compactSpacing: CGFloat = 8
    static let focusReserve: CGFloat = 16

    static let focusRingWidth: CGFloat = 4
    static let focusRingOffset: CGFloat = 4
    static let focusShadowRadius: CGFloat = 21
    static let focusShadowOffset: CGFloat = 12

    static let cardCornerRadius: CGFloat = 16
    static let rowCornerRadius: CGFloat = 12
    static let controlCornerRadius: CGFloat = 14
    static let badgeCornerRadius: CGFloat = 8

    static let controlHeight: CGFloat = 60
    static let primaryControlHeight: CGFloat = 72
    static let controlHorizontalPadding: CGFloat = 24

    static let videoCardSize = CGSize(width: 384, height: 216)
    static let collectionArtworkSize: CGFloat = 252
    static let songRowHeight: CGFloat = 108
    static let songCardWidth: CGFloat = 540
    static let songArtworkSize: CGFloat = 84
    static let miniPlayerArtworkSize: CGFloat = 96
    static let nowPlayingArtworkSize: CGFloat = 420
    static let nowPlayingCompactArtworkSize: CGFloat = 320
}
