import SwiftUI

struct EnglobedFocusStyle: ViewModifier {
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var kind: EnglobedFocusKind
    var radius: CGFloat? = nil
    var showsRing = true

    func body(content: Content) -> some View {
        let metrics = EnglobedTheme.metrics
        let scale = reduceMotion ? 1 : (focused ? kind.scale(metrics: metrics) : 1)
        let shadowOpacity = focused && !reduceMotion ? metrics.focusShadowOpacity : 0

        content
            .scaleEffect(scale)
            .shadow(
                color: .black.opacity(shadowOpacity),
                radius: focused && !reduceMotion ? metrics.focusShadowRadius : 0,
                y: focused && !reduceMotion ? metrics.focusShadowOffset : 0
            )
            .focusRing(
                showsRing && focused,
                radius: radius ?? kind.cornerRadius(metrics: metrics)
            )
            .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
    }
}
