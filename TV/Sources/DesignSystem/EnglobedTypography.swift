import SwiftUI

struct EnglobedTypography: Equatable {
    let metrics: EnglobedMetrics

    func callAsFunction(_ size: CGFloat, _ weight: EnglobedTheme.Weight = .regular) -> Font {
        EnglobedTheme.font(size, weight)
    }

    func body(_ weight: EnglobedTheme.Weight = .regular) -> Font {
        scaled(19, weight, relativeTo: .body)
    }

    func metadata(_ weight: EnglobedTheme.Weight = .regular) -> Font {
        scaled(16, weight, relativeTo: .caption)
    }

    func title(_ weight: EnglobedTheme.Weight = .regular) -> Font {
        scaled(22, weight, relativeTo: .title2)
    }

    func hero(_ weight: EnglobedTheme.Weight = .regular) -> Font {
        scaled(30, weight, relativeTo: .largeTitle)
    }

    private func scaled(_ size: CGFloat, _ weight: EnglobedTheme.Weight, relativeTo textStyle: Font.TextStyle) -> Font {
        .custom(
            EnglobedTheme.fontName(for: weight),
            size: metrics.px(size),
            relativeTo: textStyle
        )
    }
}
