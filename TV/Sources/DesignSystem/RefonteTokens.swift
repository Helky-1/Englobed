import SwiftUI

extension EnglobedTheme {
    enum Design {
        static var background: Color {
            EnglobedTheme.custom.background ?? Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255)
        }
        static let ink = Color(red: 11 / 255, green: 13 / 255, blue: 16 / 255)
        static let opaqueSurface = Color(red: 28 / 255, green: 31 / 255, blue: 37 / 255)
        static let primaryText = Color.white
        static let secondaryText = Color(red: 227 / 255, green: 230 / 255, blue: 234 / 255)
        static let tertiaryText = Color(red: 174 / 255, green: 180 / 255, blue: 189 / 255)
        static let overlaySecondaryText = Color(red: 207 / 255, green: 213 / 255, blue: 220 / 255)
        static let focus = Color.white
        static var accent: Color { EnglobedTheme.brand500 }
        static let live = Color.red
        static let error = Color(red: 1, green: 0.45, blue: 0.45)
        static let border = Color.white.opacity(0.21)
        static let selection = Color.white.opacity(0.28)
        static let progressTrack = Color.white.opacity(0.35)

        static let space8: CGFloat = 8
        static let space16: CGFloat = 16
        static let space24: CGFloat = 24
        static let space40: CGFloat = 40
        static let space64: CGFloat = 64
        static let pageHorizontalMargin: CGFloat = 80
        static let pageVerticalMargin: CGFloat = 60
        static let thumbnailRadius: CGFloat = 20
        static let panelRadius: CGFloat = 32
        static let badgeRadius: CGFloat = 8
        static let sectionSpacing: CGFloat = 48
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
        static let rowSpacing: CGFloat = 100
        static let gridWidth3: CGFloat = 560
        static let gridWidth4: CGFloat = 410
        static let gridWidth5: CGFloat = 320
        static let gridWidth6: CGFloat = 260
        static let focusReserve: CGFloat = 96
        static let commandFocusScale: CGFloat = 1.08
        static let cardFocusScale: CGFloat = 1.06
        static let focusShadowOpacity: Double = 0.6
        static let focusShadowRadius: CGFloat = 50
        static let focusShadowY: CGFloat = 24
        static let fadeFast: Double = 0.2
        static let fadeBase: Double = 0.25
        static let fadeSlow: Double = 0.3

        enum FontRole {
            case title1
            case title2
            case title3
            case headline
            case callout
            case body
            case caption1
            case caption2

            var textStyle: Font.TextStyle {
                switch self {
                case .title1: return .largeTitle
                case .title2: return .title
                case .title3: return .title2
                case .headline: return .headline
                case .callout: return .callout
                case .body: return .body
                case .caption1: return .caption
                case .caption2: return .caption2
                }
            }
        }

        static func font(_ role: FontRole, _ weight: Font.Weight = .regular) -> Font {
            .system(role.textStyle, design: .default, weight: weight)
        }

        static func mono(_ role: FontRole, _ weight: Font.Weight = .regular) -> Font {
            .system(role.textStyle, design: .monospaced, weight: weight)
        }

        static func icon(_ size: CGFloat = 32, _ weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight)
        }

        static func animation(reduceMotion: Bool, duration: Double = fadeFast) -> Animation? {
            reduceMotion ? nil : .easeOut(duration: duration)
        }
    }
}
