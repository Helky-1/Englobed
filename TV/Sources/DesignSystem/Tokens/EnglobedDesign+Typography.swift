import SwiftUI

extension EnglobedDesign {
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
}
