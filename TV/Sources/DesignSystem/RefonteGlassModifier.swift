import SwiftUI

struct RefonteGlassModifier<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    let shape: S
    let variant: RefonteGlassVariant
    let borderOpacity: Double

    @ViewBuilder
    func body(content: Content) -> some View {
        let resolvedBorderOpacity = contrast == .increased
            ? 0.24
            : min(0.24, max(0.18, borderOpacity))
        let border = shape.stroke(Color.white.opacity(resolvedBorderOpacity), lineWidth: 1)

        if reduceTransparency {
            content
                .background(shape.fill(EnglobedTheme.Design.opaqueSurface))
                .overlay { border }
        } else if #available(tvOS 26.0, *) {
            switch variant {
            case .regular:
                content
                    .glassEffect(.regular, in: shape)
                    .overlay { border }
            case .clear(let overLightContent):
                content
                    .background {
                        if overLightContent {
                            shape.fill(Color.white.opacity(0.35))
                        }
                    }
                    .glassEffect(.clear, in: shape)
                    .overlay { border }
            }
        } else {
            content
                .background(shape.fill(.regularMaterial))
                .overlay { border }
        }
    }
}

extension Color {
    func englobedGlass<S: Shape>(
        shape: S,
        variant: RefonteGlassVariant = .regular,
        borderOpacity: Double = 0.21
    ) -> some View {
        modifier(RefonteGlassModifier(shape: shape, variant: variant, borderOpacity: borderOpacity))
    }
}

#if DEBUG
#Preview("Regular") {
    Color.clear
        .frame(width: 240, height: 84)
        .englobedGlass(shape: Capsule())
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Clear sur fond clair") {
    ZStack {
        Color.white
        Color.clear
            .frame(width: 240, height: 84)
            .englobedGlass(shape: Capsule(), variant: .clear(overLightContent: true))
    }
    .frame(width: 320, height: 160)
}
#endif
