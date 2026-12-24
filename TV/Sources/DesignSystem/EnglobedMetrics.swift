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
    var railOpenWidth: CGFloat { px(576) }
    var railSolidShade: CGFloat { px(12 + 232 + 32) }
}
