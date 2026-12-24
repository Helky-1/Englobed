import SwiftUI

struct EnglobedGlassSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var cornerRadius: CGFloat
    var elevated = false

    func body(content: Content) -> some View {
        let colors = EnglobedTheme.colors
        let metrics = EnglobedTheme.metrics
        let fill: Color

        if reduceTransparency {
            fill = elevated ? colors.surfaceElevated : colors.surface
        } else {
            fill = elevated ? colors.glassElevated : colors.glass
        }

        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(colors.border, lineWidth: metrics.borderWidth)
            }
    }
}

extension View {
    func englobedGlassSurface(
        cornerRadius: CGFloat = EnglobedTheme.metrics.panelCornerRadius,
        elevated: Bool = false
    ) -> some View {
        modifier(EnglobedGlassSurface(cornerRadius: cornerRadius, elevated: elevated))
    }
}
